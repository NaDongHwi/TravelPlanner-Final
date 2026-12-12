package com.travel.planner.service;
import com.travel.planner.dto.TransitLegDto;
import com.travel.planner.dto.PlanRequest;
import com.travel.planner.util.TimeUtil;
import com.travel.planner.util.OpeningHours;
import java.util.*;

/** A displayed transit duration must fit between consecutive stops, before saving as well as on legacy reads. */
public final class TimelineConsistency {
    private TimelineConsistency(){}
    static int ceiling(int minute){return ((minute+4)/5)*5;}
    /** 고정 일정에 맞추려고 숙소를 일찍 나설 때 가장 이른 시각 */
    static final int EARLIEST_LEAVE_MIN=5*60;
    public static void repair(List<PlanService.DayPlan> days,RailRouteService routes,PlanRequest request,List<String> warnings){
        repair(days,days.size(),routes,request,warnings);
    }
    /** totalDays: 여행 전체 일수 (하루만 다시 짤 때 days 에는 그 날 하나만 들어 있다) */
    public static void repair(List<PlanService.DayPlan> days,int totalDays,RailRouteService routes,PlanRequest request,List<String> warnings){
        for(var day:days){
            PlanGenerationJobs.progress(day.getDayNumber()+"/"+totalDays+"일차 이동 시간과 도착 시각을 확인하고 있습니다.");
            var originals=new ArrayList<>(day.getItems());
            int deadline=request.getPreferredEndTime()==null?22*60:TimeUtil.toMinutes(request.getPreferredEndTime());
            int hardLimit=Integer.MAX_VALUE;
            // Consent applies only to this day's end. Never carry an overrun into tomorrow.
            if(day.getDayNumber()<totalDays)hardLimit=1440+9*60-1;
            if(day.getDayNumber()==totalDays && request.getOutCity()!=null && !request.getOutCity().isBlank()) {
                Integer flight=PlanService.takeoffMinutes(request.getOutTime());if(flight!=null){hardLimit=Math.min(hardLimit,flight-120);deadline=Math.min(deadline,flight-120);}
            }
            // 이른 고정 일정 때문에 일정 엔진이 9시보다 일찍 출발하게 짠 날은 그 출발 시각을 그대로 둔다
            boolean hasFixed=originals.stream().anyMatch(i->i.getType()==PlanService.SimulatedItinerary.Type.FIXED);
            while(true) {
                PlanGenerationJobs.checkCancellation();
                var adjusted=new ArrayList<PlanService.SimulatedItinerary>();
                PlanService.SimulatedItinerary previous=null;
                boolean retry=false;
                for(var item:originals){
                    int travel=item.getTravelMinutes();int start=item.getStartMin();Integer end=item.getEndMin();
                    // 숙소 출발은 오전 9시로 맞춘다. 단 마지막 날 이른 출국편 때문에 9시 전에 나서는 경우는 그대로 둔다.
                    boolean earlyExit=day.getDayNumber()==totalDays && start<9*60;
                    boolean earlyForFixed=hasFixed && start<9*60;
                    if(previous==null && day.getDayNumber()>1 && !earlyExit && !earlyForFixed && item.getType()==PlanService.SimulatedItinerary.Type.START && PlanService.isLodging(item.getPlace())){
                        if(end!=null)end+=9*60-start;
                        start=9*60;
                    }
                    if(previous!=null){
                        if(previous.getLatitude()!=null && item.getLatitude()!=null){
                            var leg=routes.leg(previous.getLatitude(),previous.getLongitude(),previous.getDisplayName(),item.getLatitude(),item.getLongitude(),item.getDisplayName(),request.legTransport(),travel,day.getDate(),previous.getEndMin()==null?previous.getStartMin():previous.getEndMin());
                            if(leg!=null)travel=leg.getMinutes();
                        }
                        int departure=previous.getEndMin()==null?previous.getStartMin():previous.getEndMin();
                        int earliest=ceiling(departure+travel);
                        if(item.getType()==PlanService.SimulatedItinerary.Type.END)start=earliest;
                        if(start<earliest && item.getType()==PlanService.SimulatedItinerary.Type.FIXED){
                            // 고정 일정에 늦는다: 실패시키지 않고
                            //  1) 바로 앞이 숙소 출발이면 그만큼 일찍 나선다 (새벽 5시까지)
                            //  2) 앞에 넣은 방문지·자유 시간이 있으면 가장 가까운 것부터 빼고 다시 맞춘다
                            int late=earliest-start;
                            if(previous.getType()==PlanService.SimulatedItinerary.Type.START && adjusted.size()==1){
                                int leave=((previous.getStartMin()-late)/5)*5;
                                if(leave>=EARLIEST_LEAVE_MIN){
                                    var moved=new PlanService.SimulatedItinerary(previous.getType(),previous.getPlace(),previous.getTitle(),leave,
                                        previous.getEndMin()==null?null:previous.getEndMin()-(previous.getStartMin()-leave),previous.getTravelMinutes(),previous.getLatitude(),previous.getLongitude());
                                    adjusted.set(0,moved);previous=moved;
                                    String note=day.getDayNumber()+"일차는 고정 일정 '"+item.getDisplayName()+"'에 맞추려고 "+TimeUtil.format(leave)+"에 숙소를 나섭니다.";
                                    if(!warnings.contains(note))warnings.add(note);
                                    earliest=ceiling((moved.getEndMin()==null?moved.getStartMin():moved.getEndMin())+travel);
                                }
                            }else{
                                int at=originals.indexOf(item);
                                for(int i=at-1;i>=0;i--){
                                    var t=originals.get(i).getType();
                                    if(t==PlanService.SimulatedItinerary.Type.VISIT || t==PlanService.SimulatedItinerary.Type.FREE){originals.remove(i);retry=true;break;}
                                }
                                if(retry){
                                    if(!warnings.contains("이동 시간을 확보하기 위해 일부 방문지를 조정했습니다."))warnings.add("이동 시간을 확보하기 위해 일부 방문지를 조정했습니다.");
                                    break;
                                }
                            }
                        }
                        if(start<earliest){
                            if(item.getType()==PlanService.SimulatedItinerary.Type.FIXED)throw new PlanGenerationException("고정 일정 '"+item.getDisplayName()+"'에 이동 시간상 도착할 수 없습니다. 시작 시간을 조정해주세요.");
                            int dwell=end==null?0:Math.max(0,end-start);start=earliest;if(end!=null)end=start+dwell;
                        }
                    }
                    if(item.getType()==PlanService.SimulatedItinerary.Type.VISIT && item.getPlace()!=null && !"교통".equals(item.getCategory())) {
                        var intervals=OpeningHours.intervalsOn(item.getPlace(),day.getDate());
                        final int visitStart=start,visitEnd=end==null?start:end;
                        if(intervals!=null && intervals.stream().noneMatch(iv->visitStart>=iv[0] && visitEnd<=iv[1]))continue;
                    }
                    var copy=new PlanService.SimulatedItinerary(item.getType(),item.getPlace(),item.getTitle(),start,end,travel,item.getLatitude(),item.getLongitude());
                    adjusted.add(copy);previous=copy;
                }
                if(retry)continue;
                if(adjusted.isEmpty())throw new PlanGenerationException("이동 시간을 만족하는 방문 일정을 만들 수 없습니다.");
                var last=adjusted.getLast();int finish=last.getEndMin()==null?last.getStartMin():last.getEndMin();
                if(finish<=deadline){day.getItems().clear();day.getItems().addAll(adjusted);break;}
                PlanGenerationJobs.progress(day.getDayNumber()+"일차 종료 시각 안에 맞는 대안을 찾고 있습니다.");
                int remove=-1;
                // Remove discretionary free time first, then optional visits; fixed appointments,
                // transport, meals and overnight anchors are retained.
                for(int i=originals.size()-1;i>=0;i--)if(originals.get(i).getType()==PlanService.SimulatedItinerary.Type.FREE){remove=i;break;}
                if(remove<0)for(int i=originals.size()-1;i>=0;i--)if(originals.get(i).getType()==PlanService.SimulatedItinerary.Type.VISIT && !"교통".equals(originals.get(i).getCategory())){remove=i;break;}
                if(remove<0){
                    System.getLogger(TimelineConsistency.class.getName()).log(System.Logger.Level.INFO,
                        "Day {0}: no removable stops remain; finish={1}, preferredLimit={2}, flightLimit={3}",day.getDayNumber(),finish,deadline,hardLimit);
                    boolean onlyAnchors=adjusted.stream().allMatch(i->i.getType()==PlanService.SimulatedItinerary.Type.START || i.getType()==PlanService.SimulatedItinerary.Type.END);
                    // 늦은 밤 입국: 1일차는 공항에서 숙소로 가는 것뿐이라 줄일 것이 없다. 묻거나 실패시키지 않고,
                    // 실제 여행자처럼 막차·심야버스·택시나 공항 근처 숙소를 안내한다.
                    if(day.getDayNumber()==1 && onlyAnchors && TimeUtil.parseFlightTime(request.getInTime())!=null
                            && totalDays>1 && finish<1440+9*60){
                        day.getItems().clear();day.getItems().addAll(adjusted);
                        int leave=adjusted.getFirst().getEndMin()==null?adjusted.getFirst().getStartMin():adjusted.getFirst().getEndMin();
                        String arrive=(finish>=1440?"다음날 ":"")+TimeUtil.format(finish);
                        warnings.add(leave>=PlanService.LAST_TRAIN_MIN
                            ? "1일차는 늦은 밤 입국이라 공항에서 숙소로 이동만 넣었습니다(숙소 도착 "+arrive+"). 공항 철도 막차가 끊긴 시간일 수 있어 공항 리무진·심야버스나 택시를 이용하거나, 첫날 밤은 공항 근처 숙소에서 묵는 것을 권합니다."
                            : "1일차는 늦은 입국이라 공항에서 숙소로 이동만 넣었습니다(숙소 도착 "+arrive+"). 공항 철도 막차 시간을 미리 확인해 두세요.");
                        break;
                    }
                    // 당일치기인데 입국과 출국 사이가 너무 짧다: 공항 밖으로 나갈 시간이 없다는 것을 알기 쉽게 알린다
                    if(totalDays==1 && onlyAnchors && PlanService.isAirport(adjusted.getFirst().getPlace()) && PlanService.isAirport(last.getPlace())){
                        if(finish<=hardLimit){
                            day.getItems().clear();day.getItems().addAll(adjusted);
                            warnings.add("입국 후 출국까지 시간이 짧아 공항 밖 일정은 넣지 않았습니다. 공항 안에서 식사·쇼핑하며 기다리는 일정입니다.");
                            break;
                        }
                        throw new PlanGenerationException("입국("+request.getInTime()+")부터 출국("+request.getOutTime()+")까지 공항 밖에서 보낼 시간이 없습니다. "
                            +"입국 심사·짐 찾기(약 1시간 30분)와 출국 수속(출발 2시간 전 도착), 공항 오가는 시간을 빼면 남는 시간이 없으니 날짜나 입·출국 시간을 확인해 주세요.");
                    }
                    // 이른 출국편: 마지막 날은 숙소에서 공항으로 가는 것뿐이다. 수속 마감보다 늦을 수 있다는 안내(엔진 경고)와 함께 그대로 둔다.
                    if(day.getDayNumber()==totalDays && day.getDayNumber()>1 && onlyAnchors && adjusted.getFirst().getStartMin()<9*60){
                        day.getItems().clear();day.getItems().addAll(adjusted);
                        String note=day.getDayNumber()+"일차는 출국 수속 마감("+TimeUtil.format(deadline)+")에 빠듯합니다. 택시를 이용하거나 전날 밤을 공항 근처 숙소에서 묵는 것을 권합니다.";
                        if(!warnings.contains(note))warnings.add(note);
                        break;
                    }
                    if(day.getDayNumber()<totalDays && finish>=1440+9*60)
                        throw new PlanGenerationException(day.getDayNumber()+"일차 이동이 다음 날 오전 9시 이후까지 이어져 다음 날 일정과 겹칩니다. 다음 날 시작은 오전 9시로 유지하므로 이동 구간·방문 지역 또는 숙소를 조정해야 합니다.");
                    // Ask only after trying the within-limit alternatives. Departure flights are
                    // immutable; a previous day's consent cannot answer for this day.
                    if(finish<=hardLimit && PlanGenerationJobs.requestEndTimeExtension(day.getDayNumber(),day.getDate(),deadline,finish,adjusted.getFirst().getDisplayName(),last.getDisplayName())){
                        day.getItems().clear();day.getItems().addAll(adjusted);
                        warnings.add(day.getDayNumber()+"일차는 사용자 허용에 따라 설정한 종료 시각 "+TimeUtil.format(deadline)+"을 넘겨 "+(finish>=1440?"다음날 ":"")+TimeUtil.format(finish)+"에 종료합니다.");
                        break;
                    }
                    throw new PlanGenerationException(day.getDayNumber()+"일차는 "+adjusted.getFirst().getDisplayName()+"에서 "+last.getDisplayName()+"까지 이동하면 "+(finish>=1440?"다음날 ":"")+TimeUtil.format(finish)+"에 도착하여 종료 시각 "+TimeUtil.format(deadline)+"을 넘습니다. 해당 일차의 숙소·지역 또는 종료 시각을 조정해주세요.");
                }
                originals.remove(remove);
                if(!warnings.contains("이동 시간을 확보하기 위해 일부 방문지를 조정했습니다."))warnings.add("이동 시간을 확보하기 위해 일부 방문지를 조정했습니다.");
            }
        }
    }
    public static void repairSaved(List<Map<String,Object>> timeline) {
        Map<Integer,Integer> ends=new HashMap<>();
        for(var item:timeline){
            int day=((Number)item.get("day")).intValue();Integer start=TimeUtil.parseClock((String)item.get("time"));if(start==null)continue;
            Integer end=TimeUtil.parseClock((String)item.get("endTime"));int duration=end==null?0:Math.max(0,end-start);
            int travel=item.get("transit") instanceof TransitLegDto leg?leg.getMinutes():item.get("travelMinutes") instanceof Number n?n.intValue():0;
            if(ends.containsKey(day))start=Math.max(start,ceiling(ends.get(day)+travel));
            item.put("time",TimeUtil.format(start));if(end!=null)item.put("endTime",TimeUtil.format(start+duration));
            ends.put(day,start+duration);
        }
    }
}
