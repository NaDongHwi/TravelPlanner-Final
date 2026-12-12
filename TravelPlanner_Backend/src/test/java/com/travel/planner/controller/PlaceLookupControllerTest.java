package com.travel.planner.controller;
import com.travel.planner.entity.Place;
import org.junit.jupiter.api.Test;
import static org.junit.jupiter.api.Assertions.*;

/** 숙소·고정 일정 장소 확인: 일본 안에서 찾은 곳만 "있음" */
class PlaceLookupControllerTest {
 private static Place at(double lat,double lng,String address){var p=new Place();p.setName("하카타역");p.setAddress(address);p.setLatitude(lat);p.setLongitude(lng);p.setPlaceId("x");return p;}
 @Test void placeInJapanIsFound(){
  var body=PlaceLookupController.describe(at(33.59,130.42,"일본 〒812-0012 후쿠오카현 후쿠오카시 하카타구"));
  assertEquals(true,body.get("found"));assertEquals("하카타역",body.get("name"));
 }
 @Test void japaneseAddressWithoutCountryNameIsFound(){
  // 구글은 일본 지역 기준으로 찾으면 주소에서 나라 이름을 뺀다
  assertEquals(true,PlaceLookupController.describe(at(34.668,135.501,"〒542-0071 오사카부 오사카시 주오구 도톤보리")).get("found"));
  assertEquals(true,PlaceLookupController.describe(at(33.59,130.42,"〒812-0012 福岡県福岡市博多区")).get("found"));
 }
 @Test void russianPlaceInsideTheBoxIsNotFound(){
  assertEquals(false,PlaceLookupController.describe(at(43.12,131.89,"Russia, Vladivostok")).get("found"));
 }
 @Test void missingOrForeignPlaceIsNotFound(){
  assertEquals(false,PlaceLookupController.describe(null).get("found"));
  assertEquals(false,PlaceLookupController.describe(at(37.56,126.97,"대한민국 서울특별시 중구")).get("found")); // 서울
 }
 @Test void mapSearchKeepsOnlyJapaneseCandidatesAndCaches(){
  int[] calls={0};
  var maps=new com.travel.planner.service.GoogleMapsService(null){
   @Override public java.util.List<Place> searchPlaceCandidates(String q,Double lat,Double lng,String lang){
    calls[0]++;return java.util.List.of(at(34.668,135.501,"오사카부 오사카시 주오구"),at(37.56,126.97,"대한민국 서울특별시 중구"));}
   @Override public java.util.List<Place> placesAround(double lat,double lng,double r,String lang){
    calls[0]++;return java.util.List.of(at(lat,lng,"오사카부 오사카시"));}
  };
  var c=new PlaceLookupController(maps);
  var found=(java.util.List<?>)c.search("  하카타 ",34.6,135.5).get("results");
  assertEquals(1,found.size()); // 서울은 뺀다
  c.search("하카타",34.6001,135.5001); // 같은 검색·거의 같은 위치는 다시 묻지 않는다
  assertEquals(1,calls[0]);
  assertEquals(1,((java.util.List<?>)c.nearby(34.6687,135.5013).get("results")).size());
  assertEquals(0,((java.util.List<?>)c.nearby(13.75,100.5).get("results")).size()); // 일본 밖 좌표는 묻지도 않는다
  assertEquals(2,calls[0]);
  assertEquals(0,((java.util.List<?>)c.search(" ",null,null).get("results")).size());
 }
}
