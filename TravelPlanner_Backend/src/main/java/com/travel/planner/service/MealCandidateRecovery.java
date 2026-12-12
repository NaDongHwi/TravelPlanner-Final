package com.travel.planner.service;

import com.travel.planner.entity.Place;
import com.travel.planner.util.*;
import org.springframework.stereotype.Service;
import lombok.RequiredArgsConstructor;
import java.util.*;

/** Bounded local recovery: retain real places and validate their opening/travel windows. */
@Service
@RequiredArgsConstructor
public class MealCandidateRecovery {
    private final GoogleMapsService google;
    private final SupplementalFoodService food;
    /** 빈 식사 자리를 채우려고 구글을 다시 검색하는 횟수: 빈자리 1곳당 3번, 일정 하나에 최소 12번·최대 30번 (긴 일정에서 12번으로는 모자랐다) */
    static final int MIN_SEARCHES=12;
    static final int MAX_SEARCHES=300;   // 1년 일정도 구글 검색은 이만큼까지만 (검색 1번 약 50원)
    static final int SEARCHES_PER_MISSING_MEAL=3;
    static int searchBudget(int missingMeals){return Math.min(MAX_SEARCHES,Math.max(MIN_SEARCHES,missingMeals*SEARCHES_PER_MISSING_MEAL));}
    @org.springframework.beans.factory.annotation.Autowired(required=false)
    private RailRouteService routes;
    static boolean missing(PlanService.SimulatedItinerary item){
        return item.getType()==PlanService.SimulatedItinerary.Type.MEAL && item.getPlace()==null
            && (item.getTitle()==null || (!item.getTitle().contains(ON_THE_MOVE) && !item.getTitle().contains(LIGHT_MEAL)));
    }
    /** 외딴 곳(전망대·산 위 등)이라 어느 식당에 다녀와도 다음 일정에 늦는 식사 자리 */
    static final String LIGHT_MEAL="간단한 식사";
    /** 도시를 옮기는 긴 이동 사이의 식사: 역 도시락(에키벤)이나 역 안 식당에서 먹는다 */
    static final String ON_THE_MOVE="이동 중 식사";
    /** 앞뒤 장소가 이만큼(km) 떨어져 있으면 도시를 옮기는 이동으로 본다 */
    static final double MOVE_KM=30;
    private static boolean located(Place p){return p!=null && p.getLatitude()!=null && p.getLongitude()!=null && !(p.getLatitude()==0 && p.getLongitude()==0);}
    public PlanService.TripPlan complete(PlanService.TripInput input,PlanService.TripPlan initial,PlanService engine){
        var plan=initial;
        var searched=new ArrayList<double[]>();
        int missingMeals=(int)plan.getDays().stream().flatMap(d->d.getItems().stream()).filter(MealCandidateRecovery::missing).count();
        int budget=searchBudget(missingMeals);
        Set<String> known=new HashSet<>();for(var p:input.candidates)known.add(p.getPlaceId());
        for(int round=0;round<2;round++){
            int added=0;double radius=round==0?1500:4000;
            for(var day:plan.getDays()){
                Place previous=null;
                for(int index=0;index<day.getItems().size();index++){
                    var item=day.getItems().get(index);
                    if(located(item.getPlace()))previous=item.getPlace();
                    if(!missing(item))continue;
                    var anchors=new ArrayList<Place>();
                    Double ownLat=item.getLatitude(),ownLng=item.getLongitude();
                    if(ownLat!=null && ownLng!=null && !(ownLat==0 && ownLng==0)){
                        var own=new Place();own.setLatitude(ownLat);own.setLongitude(ownLng);own.setCity(previous!=null?previous.getCity():day.getCity());anchors.add(own);
                    }
                    if(previous!=null)anchors.add(previous);
                    for(int next=index+1;next<day.getItems().size();next++)if(located(day.getItems().get(next).getPlace())){anchors.add(day.getItems().get(next).getPlace());break;}
                    var lodging=input.lodgingByNight.get(day.getDayNumber());if(located(lodging))anchors.add(lodging);
                    if(anchors.isEmpty())for(var candidate:day.getItems())if(located(candidate.getPlace())){anchors.add(candidate.getPlace());break;}
                    // 입국 직후·출국 직전 식사는 공항 안이나 공항 근처 식당이 가장 현실적이므로 공항 주변을 먼저 찾는다
                    anchors.sort(Comparator.comparingInt(anchor->PlanService.isAirport(anchor)?0:1));
                    for(var anchor:anchors){
                        if(searched.size()>=(round==0?budget/2:budget))break;
                        double lat=anchor.getLatitude(),lng=anchor.getLongitude();
                        if(searched.stream().anyMatch(at->at[2]>=radius && DistanceUtil.calculateDistance(at[0],at[1],lat,lng)<0.8))continue;
                        searched.add(new double[]{lat,lng,radius});
                        String city=anchor.getCity()!=null?anchor.getCity():day.getCity();
                        PlanGenerationJobs.progress(day.getDayNumber()+"일차 식사 장소 주변의 실제 식당을 확인하고 있습니다.");
                        var found=(round==0?google.findNearbyRestaurants(city,lat,lng):google.searchRestaurantsNear(lat,lng,radius,city)).stream()
                            .filter(MealCandidateRecovery::located)
                            .filter(p->DistanceUtil.calculateDistance(lat,lng,p.getLatitude(),p.getLongitude())<=radius/1000)
                            .filter(p->PlaceKind.of(p)==PlaceKind.RESTAURANT || PlaceKind.of(p)==PlaceKind.BAR)
                            .filter(p->!known.contains(p.getPlaceId())).toList();
                        for(var restaurant:food.cacheSearchResults(city,found))if(known.add(restaurant.getPlaceId())){input.candidates.add(restaurant);added++;}
                    }
                }
            }
            if(added>0)plan=engine.planTrip(input);
            if(plan.getDays().stream().flatMap(d->d.getItems().stream()).noneMatch(MealCandidateRecovery::missing))return plan;
        }
        fillExistingSlots(input,plan);
        markMealsOnTheMove(plan);
        markRemoteMeals(input,plan);
        for(var day:plan.getDays())for(int index=0;index<day.getItems().size();index++){
            var item=day.getItems().get(index);if(!missing(item))continue;
            System.out.println("[식당] "+day.getDayNumber()+"일차 "+item.getTime()+" 식사 자리를 채우지 못함: 검색 "+searched.size()+"/"+budget+"회 사용, 처음 빈자리 "+missingMeals+"곳");
            System.out.println("[식당]   "+diagnose(input,day,index));
            throw new PlanGenerationException(day.getDayNumber()+"일차 "+item.getTime()+"에 이동·영업시간 조건을 만족하는 식당을 찾지 못했습니다. 식사 장소를 확정하지 못한 일정은 저장하지 않았습니다.");
        }
        return plan;
    }

    /**
     * 끝까지 못 채운 식사 자리 가운데, 앞 장소와 다음 장소가 다른 도시(30km 넘게 떨어짐)인 자리는
     * "이동 중 식사"로 바꾼다. 도시를 옮기는 날 점심처럼 어느 쪽 식당에 들렀다 가도 다음 일정에 늦는 자리라,
     * 식당을 못 찾았다고 일정 전체를 버리는 대신 역 도시락·역 안 식당으로 안내한다.
     */
    static void markMealsOnTheMove(PlanService.TripPlan plan){
        for(var day:plan.getDays())for(int index=0;index<day.getItems().size();index++){
            var item=day.getItems().get(index);if(!missing(item))continue;
            PlanService.SimulatedItinerary before=null,after=null;
            for(int i=index-1;i>=0;i--)if(located(day.getItems().get(i).getPlace())){before=day.getItems().get(i);break;}
            for(int i=index+1;i<day.getItems().size();i++)if(located(day.getItems().get(i).getPlace())){after=day.getItems().get(i);break;}
            if(before==null || after==null)continue;
            double km=DistanceUtil.calculateDistance(before.getPlace().getLatitude(),before.getPlace().getLongitude(),after.getPlace().getLatitude(),after.getPlace().getLongitude());
            if(km<=MOVE_KM)continue;
            String label=item.getTitle()==null?"":item.getTitle().replaceAll("\\s*식사.*$","").trim();
            String title=(label.isEmpty()?"":label+" ")+ON_THE_MOVE+" (역 도시락·역 안 식당)";
            day.getItems().set(index,new PlanService.SimulatedItinerary(PlanService.SimulatedItinerary.Type.MEAL,null,title,
                item.getStartMin(),item.getEndMin(),item.getTravelMinutes(),item.getLatitude(),item.getLongitude()));
        }
    }

    /**
     * 끝까지 못 채운 같은 도시 안의 식사 자리 가운데, 가까운 식당·카페 어디에 다녀와도 30분을 먹을 시간이 안 남는 자리
     * (외딴 전망대 두 곳 사이처럼)는 "간단한 식사"로 안내한다. 식당이 시간은 맞는데 다른 이유로 못 넣은 자리는 그대로 둔다.
     */
    void markRemoteMeals(PlanService.TripInput input,PlanService.TripPlan plan){
        for(var day:plan.getDays())for(int index=0;index<day.getItems().size();index++){
            var item=day.getItems().get(index);if(!missing(item))continue;
            PlanService.SimulatedItinerary before=null,after=null;
            for(int i=index-1;i>=0;i--)if(located(day.getItems().get(i).getPlace())){before=day.getItems().get(i);break;}
            for(int i=index+1;i<day.getItems().size();i++)if(located(day.getItems().get(i).getPlace())){after=day.getItems().get(i);break;}
            if(before==null)continue;
            // 다음 장소가 없어도(그날 마지막 식사) 본다: 외딴 전망대에서 하루가 끝나는 날의 저녁
            Integer best=bestMealMinutes(input,day,item,before,after);
            if(best!=null && best>=30)continue;   // 시간은 되는 식당이 있었다: 다른 이유라 실패로 둔다
            String label=item.getTitle()==null?"":item.getTitle().replaceAll("\\s*식사.*$","").trim();
            String title=(label.isEmpty()?"":label+" ")+LIGHT_MEAL+(best==null?" (근처 8km 안에 식당이 없어요 · 매점·편의점)":" (근처 식당까지 오가기엔 시간이 짧아요 · 매점·편의점)");
            day.getItems().set(index,new PlanService.SimulatedItinerary(PlanService.SimulatedItinerary.Type.MEAL,null,title,
                item.getStartMin(),item.getEndMin(),item.getTravelMinutes(),item.getLatitude(),item.getLongitude()));
            System.out.println("[식당] "+day.getDayNumber()+"일차 "+item.getTime()+" 은 가까운 식당에 다녀올 시간이 없어 간단한 식사로 안내합니다 (가장 길게 먹을 수 있는 시간 "+(best==null?0:best)+"분)");
        }
    }

    /** 앞 장소에서 가까운 식당·카페 10곳 가운데, 그 시간에 문을 열었고 다녀오고 나서 먹을 수 있는 가장 긴 시간(분). 근처에 없으면 null */
    Integer bestMealMinutes(PlanService.TripInput input,PlanService.DayPlan day,PlanService.SimulatedItinerary item,
                            PlanService.SimulatedItinerary before,PlanService.SimulatedItinerary after){
        Place origin=before.getPlace();
        int departure=before.getEndMin()==null?before.getStartMin():before.getEndMin();
        var food=new ArrayList<Place>();
        for(var p:input.candidates)if(located(p) && (PlaceKind.of(p)==PlaceKind.RESTAURANT || PlaceKind.of(p)==PlaceKind.CAFE)
            && DistanceUtil.calculateDistance(origin.getLatitude(),origin.getLongitude(),p.getLatitude(),p.getLongitude())<=8)food.add(p);
        if(food.isEmpty())return null;
        food.sort(Comparator.comparingDouble(p->DistanceUtil.calculateDistance(origin.getLatitude(),origin.getLongitude(),p.getLatitude(),p.getLongitude())));
        String mode=input.request==null?null:input.request.legTransport();
        int best=Integer.MIN_VALUE;
        for(var p:food.subList(0,Math.min(10,food.size()))){
            int there=TravelTimeEstimator.minutes(origin.getLatitude(),origin.getLongitude(),p.getLatitude(),p.getLongitude(),mode);
            if(routes!=null){var leg=routes.leg(origin.getLatitude(),origin.getLongitude(),origin.shownName(),p.getLatitude(),p.getLongitude(),p.shownName(),mode,there,day.getDate(),departure);if(leg!=null)there=leg.getMinutes();}
            int start=Math.max(item.getStartMin(),departure+there);
            int limit;
            if(after==null){
                // 다음 장소가 없으면 그 식사 자리 끝(+1시간)까지 먹으면 된다
                limit=(item.getEndMin()==null?item.getStartMin()+60:item.getEndMin())+60;
            }else{
                int back=TravelTimeEstimator.minutes(p.getLatitude(),p.getLongitude(),after.getPlace().getLatitude(),after.getPlace().getLongitude(),mode);
                if(routes!=null){var leg=routes.leg(p.getLatitude(),p.getLongitude(),p.shownName(),after.getPlace().getLatitude(),after.getPlace().getLongitude(),after.getDisplayName(),mode,back,day.getDate(),start+30);if(leg!=null)back=leg.getMinutes();}
                limit=after.getStartMin()-back;
            }
            // 그 시간에 문을 연 곳만 센다 (영업시간을 모르면 식당 11~22시, 카페 9~20시로 본다)
            var hours=OpeningHours.intervalsOn(p,day.getDate());
            if(hours==null)hours=List.of(PlaceKind.of(p)==PlaceKind.CAFE?new int[]{9*60,20*60}:USUAL_RESTAURANT_HOURS);
            for(int[] open:hours){
                int s=Math.max(start,open[0]);int e=Math.min(limit,open[1]);
                best=Math.max(best,e-s);
            }
        }
        return best==Integer.MIN_VALUE?null:best;
    }

    /** 못 채운 식사 자리의 사정 (서버 로그용): 앞뒤 장소, 쓸 수 있는 시간, 근처 식당이 왜 안 맞았는지 */
    String diagnose(PlanService.TripInput input,PlanService.DayPlan day,int index){
        var item=day.getItems().get(index);
        PlanService.SimulatedItinerary before=null,after=null;
        for(int i=index-1;i>=0;i--)if(located(day.getItems().get(i).getPlace())){before=day.getItems().get(i);break;}
        for(int i=index+1;i<day.getItems().size();i++)if(located(day.getItems().get(i).getPlace())){after=day.getItems().get(i);break;}
        StringBuilder sb=new StringBuilder();
        sb.append("도시=").append(day.getCity());
        if(before!=null)sb.append(", 앞=").append(before.getDisplayName()).append(" ~").append(clock(before.getEndMin()==null?before.getStartMin():before.getEndMin()));
        if(after!=null)sb.append(", 다음=").append(after.getDisplayName()).append(" ").append(clock(after.getStartMin()));
        if(before!=null && after!=null)sb.append(String.format(java.util.Locale.ROOT,", 앞뒤 거리 %.1fkm",DistanceUtil.calculateDistance(before.getPlace().getLatitude(),before.getPlace().getLongitude(),after.getPlace().getLatitude(),after.getPlace().getLongitude())));
        if(before==null){sb.append(", 앞 장소 없음");return sb.toString();}
        Place origin=before.getPlace();
        int near=0,noHours=0,closed=0,open=0;
        for(var p:input.candidates){
            if(!located(p) || PlaceKind.of(p)!=PlaceKind.RESTAURANT)continue;
            if(DistanceUtil.calculateDistance(origin.getLatitude(),origin.getLongitude(),p.getLatitude(),p.getLongitude())>8)continue;
            near++;
            var iv=OpeningHours.intervalsOn(p,day.getDate());
            if(iv==null){noHours++;continue;}
            int at=item.getStartMin();
            if(iv.stream().anyMatch(r->r[0]<=at+30 && r[1]>=at+60))open++;else closed++;
        }
        if(after!=null){Integer best=bestMealMinutes(input,day,item,before,after);sb.append(", 가까운 식당에 다녀오면 먹을 수 있는 시간 최대 ").append(best==null?"-":best+"분");}
        sb.append(", 앞 장소 8km 안 식당 ").append(near).append("곳 (그 시간 영업 ").append(open).append(", 영업 안 함 ").append(closed).append(", 영업시간 모름 ").append(noHours).append(")");
        return sb.toString();
    }
    private static String clock(int minutes){return String.format(java.util.Locale.ROOT,"%02d:%02d",minutes/60,minutes%60);}

    /** A whole-day rerun may miss a short valid meal window. Fill only that window with a real nearby restaurant. */
    void fillExistingSlots(PlanService.TripInput input,PlanService.TripPlan plan){
        if(input.request==null)return;
        Set<String> used=new HashSet<>();
        Map<Integer,Set<String>> usedByDay=new HashMap<>();
        for(var day:plan.getDays())for(var item:day.getItems())if(item.getPlace()!=null){
            used.add(item.getPlace().getPlaceId());usedByDay.computeIfAbsent(day.getDayNumber(),k->new HashSet<>()).add(item.getPlace().getPlaceId());
        }
        // 식사 자리는 끼니를 먹을 식당이 필요하므로 "맛집(식도락)" 제외는 여기서 적용하지 않는다
        var excluded=new ArrayList<>(ThemeVocabulary.normalizeAll(input.request.getExcludedThemes()));
        excluded.remove(ThemeVocabulary.FOOD_THEME);
        var restaurants=new ArrayList<>(input.candidates);
        restaurants.removeIf(p->!located(p) || PlaceKind.of(p)!=PlaceKind.RESTAURANT
            || ThemeVocabulary.explicitThemes(p).stream().anyMatch(excluded::contains)
            || ThemeVocabulary.inferredThemes(p).stream().anyMatch(excluded::contains));
        // 1차: 아직 안 간 식당, 앞 장소에서 4km 안 (원래 규칙)
        // 2차: 그래도 비면 8km 안, 다른 날 들렀던 식당도 허용 (같은 날 같은 식당은 안 됨). 긴 일정은 주변 식당을 다 써 버리는 일이 있다.
        // 긴 일정(8일 이상)은 1차에서도 일주일 넘게 안 간 식당은 다시 쓴다. 멀리 있는 새 식당보다 가까운 단골이 낫다.
        boolean longTrip=plan.getDays().size()>com.travel.planner.util.TripProfile.SHORT_MAX_DAYS;
        // 3차: 그래도 비면 영업시간 정보가 없는 식당도 보통 식당 시간(11:00~22:00)으로 보고 넣는다
        //      (일정 엔진도 영업시간을 모르는 식당은 이렇게 본다. 여기서만 빼서 3개월 일정이 식당 하나 때문에 실패했다)
        // 4차: 그래도 비면 카페(가벼운 식사·런치 메뉴)도 식사 장소로 본다
        var cafes=new ArrayList<>(input.candidates);
        cafes.removeIf(p->!located(p) || PlaceKind.of(p)!=PlaceKind.CAFE
            || ThemeVocabulary.explicitThemes(p).stream().anyMatch(excluded::contains)
            || ThemeVocabulary.inferredThemes(p).stream().anyMatch(excluded::contains));
        for(int pass=0;pass<4;pass++){
            double maxKm=pass==0?4:8;
            final boolean guessHours=pass>=2;
            var pool=pass==3?cafes:restaurants;
            for(var day:plan.getDays())for(int index=0;index<day.getItems().size();index++){
                var item=day.getItems().get(index);if(!missing(item))continue;
                var today=usedByDay.computeIfAbsent(day.getDayNumber(),k->new HashSet<>());
                final boolean reuse=pass>=1;
                final int dayNumber=day.getDayNumber();
                var place=fillSlot(input,day,index,pool,maxKm,guessHours,p->reuse?!today.contains(p.getPlaceId())
                    :longTrip?!usedWithin(usedByDay,dayNumber,p.getPlaceId(),REVISIT_GAP_DAYS):!used.contains(p.getPlaceId()));
                if(place!=null){used.add(place.getPlaceId());today.add(place.getPlaceId());}
            }
        }
    }

    /** 긴 일정에서 같은 식당을 다시 쓰려면 이만큼 날이 떨어져야 한다 */
    static final int REVISIT_GAP_DAYS=7;
    /** 앞뒤 gap-1 일 안에 그 식당에 간 적이 있는지 */
    static boolean usedWithin(Map<Integer,Set<String>> usedByDay,int day,String placeId,int gap){
        for(int d=day-gap+1;d<=day+gap-1;d++){var set=usedByDay.get(d);if(set!=null && set.contains(placeId))return true;}
        return false;
    }

    /** 영업시간을 모르는 식당을 볼 때 쓰는 보통 식당 시간 (일정 엔진의 기본값과 같다) */
    static final int[] USUAL_RESTAURANT_HOURS={11*60,22*60};
    private Place fillSlot(PlanService.TripInput input,PlanService.DayPlan day,int index,List<Place> restaurants,double maxKm,boolean guessHours,java.util.function.Predicate<Place> allowed){
        var item=day.getItems().get(index);
        PlanService.SimulatedItinerary previous=null,next=null;
        for(int before=index-1;before>=0;before--)if(located(day.getItems().get(before).getPlace())){previous=day.getItems().get(before);break;}
        for(int after=index+1;after<day.getItems().size();after++)if(located(day.getItems().get(after).getPlace())){next=day.getItems().get(after);break;}
        if(previous==null)return null;
        Place origin=previous.getPlace();int departure=previous.getEndMin()==null?previous.getStartMin():previous.getEndMin();
        // 공항에서 오타루처럼 멀리 이동하는 사이의 식사는 출발지 근처뿐 아니라 도착지(다음 장소) 근처 식당도 후보로 본다.
        // 출발지 근처만 보면 다음 일정 시작 전까지 먹고 이동할 시간이 모자라 자리를 못 채우는 일이 있었다.
        Place target=next==null?null:next.getPlace();
        java.util.function.ToDoubleFunction<Place> gap=p->{
            double fromOrigin=DistanceUtil.calculateDistance(origin.getLatitude(),origin.getLongitude(),p.getLatitude(),p.getLongitude());
            if(!located(target))return fromOrigin;
            return Math.min(fromOrigin,DistanceUtil.calculateDistance(target.getLatitude(),target.getLongitude(),p.getLatitude(),p.getLongitude()));
        };
        var candidates=new ArrayList<Place>();
        for(var p:restaurants)if(allowed.test(p) && gap.applyAsDouble(p)<=maxKm)candidates.add(p);
        candidates.sort(Comparator.comparingDouble(gap));
        for(var place:candidates.subList(0,Math.min(40,candidates.size()))){
            int travel=TravelTimeEstimator.minutes(origin.getLatitude(),origin.getLongitude(),place.getLatitude(),place.getLongitude(),input.request.legTransport());
            if(routes!=null){var leg=routes.leg(origin.getLatitude(),origin.getLongitude(),origin.shownName(),place.getLatitude(),place.getLongitude(),place.shownName(),input.request.legTransport(),travel,day.getDate(),departure);if(leg!=null)travel=leg.getMinutes();}
            int earliest=Math.max(item.getStartMin(),departure+travel);
            int latest=item.getEndMin()==null?earliest+60:item.getEndMin();
            if(next!=null){
                int back=TravelTimeEstimator.minutes(place.getLatitude(),place.getLongitude(),next.getLatitude(),next.getLongitude(),input.request.legTransport());
                if(routes!=null){var leg=routes.leg(place.getLatitude(),place.getLongitude(),place.shownName(),next.getLatitude(),next.getLongitude(),next.getDisplayName(),input.request.legTransport(),back,day.getDate(),earliest+30);if(leg!=null)back=leg.getMinutes();}
                // 자유 식사 자리의 끝 시각은 자리 표시용이라, 다음 일정에 늦지 않는 데까지는 써도 된다
                latest=next.getStartMin()-back;
            }
            var intervals=OpeningHours.intervalsOn(place,day.getDate());
            if(intervals==null){
                if(!guessHours)continue;
                intervals=List.of(USUAL_RESTAURANT_HOURS);
            }
            for(int[] opening:intervals){
                int start=Math.max(earliest,opening[0]);int end=Math.min(Math.min(start+60,opening[1]),latest);
                if(end-start<30)continue;
                day.getItems().set(index,new PlanService.SimulatedItinerary(PlanService.SimulatedItinerary.Type.VISIT,place,null,start,end,travel,place.getLatitude(),place.getLongitude()));
                return place;
            }
        }
        return null;
    }
}
