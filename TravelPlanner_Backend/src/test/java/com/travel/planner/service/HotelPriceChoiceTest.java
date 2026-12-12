package com.travel.planner.service;
import com.travel.planner.entity.Place;
import org.junit.jupiter.api.Test;
import java.util.*;
import java.util.concurrent.atomic.AtomicInteger;
import static org.junit.jupiter.api.Assertions.*;

/** 숙소 고르기: 가까운 후보 중 숙박비를 알 수 있는 곳을 먼저 고른다 */
class HotelPriceChoiceTest {
 Place hotel(String id,double latitude){
  Place p=new Place();p.setName(id);p.setPlaceId(id);p.setCategory("숙소");p.setLatitude(latitude);p.setLongitude(139.75);
  p.setAddress("실제 호텔 주소");p.setPhone("실제 전화번호");p.setSummary("강변 전망과 실내 수영장을 갖춘 호텔");return p;
 }
 final double[] center={35.68,139.75};
 @Test void aSlightlyFartherHotelWithAPriceWinsOverTheNearestWithout(){
  Place nearest=hotel("nearest",35.68),priced=hotel("priced",35.685);   // 약 0.55km 더 멀다
  assertSame(priced,HotelRecommendation.selectNearby(List.of(nearest,priced),center,Set.of(),null,p->p==priced));
  // 아무도 요금을 모르면 예전처럼 가장 가까운 곳
  assertSame(nearest,HotelRecommendation.selectNearby(List.of(nearest,priced),center,Set.of(),null,p->false));
 }
 @Test void aPriceDoesNotSendTravelersFarAway(){
  Place nearest=hotel("nearest",35.68),farPriced=hotel("far",35.70);   // 약 2.2km: 고르는 범위 밖
  assertSame(nearest,HotelRecommendation.selectNearby(List.of(nearest,farPriced),center,Set.of(),null,p->p==farPriced));
 }
 @Test void aPricedHotelBeyondTheFirstFourStillBeatsAnUnpricedNearestHotel(){
  // 도쿄 중심 근처: 가장 가까운 고급 호텔(1 Hotel Tokyo처럼 라쿠텐에 없는 곳)과 그 주변 네 곳이 모두 요금을 모를 때
  var hotels=new ArrayList<Place>();for(int i=0;i<6;i++)hotels.add(hotel("h"+i,35.68+i*0.0005));
  Place priced=hotels.get(5);   // 약 0.28km 더 멀다
  assertSame(priced,HotelRecommendation.selectNearby(hotels,center,Set.of(),null,p->p==priced));
 }
 @Test void checkingStopsAtTheFirstHotelWithAPrice(){
  var hotels=new ArrayList<Place>();for(int i=0;i<10;i++)hotels.add(hotel("h"+i,35.68+i*0.0005));
  var asked=new AtomicInteger();
  assertSame(hotels.get(1),HotelRecommendation.selectNearby(hotels,center,Set.of(),null,p->{asked.incrementAndGet();return p!=hotels.get(0);}));
  assertEquals(2,asked.get());
 }
 @Test void onlyTheClosestFewCandidatesAreChecked(){
  var hotels=new ArrayList<Place>();for(int i=0;i<10;i++)hotels.add(hotel("h"+i,35.68+i*0.0005));
  var asked=new AtomicInteger();
  HotelRecommendation.selectNearby(hotels,center,Set.of(),null,p->{asked.incrementAndGet();return false;});
  assertEquals(HotelRecommendation.PRICE_CHECKS,asked.get());
 }
}
