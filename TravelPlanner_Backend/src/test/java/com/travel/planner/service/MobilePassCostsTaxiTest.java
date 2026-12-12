package com.travel.planner.service;
import com.travel.planner.dto.*;
import org.junit.jupiter.api.Test;
import java.util.*;
import static org.junit.jupiter.api.Assertions.*;

/** 택시(잇는 대중교통이 없는 구간)는 차 한 대 요금 추정이라 1인 대중교통비 합계에 넣지 않고 따로 낸다 */
class MobilePassCostsTaxiTest {
 private static AiRouteResponse.TimelineItem row(int day,String source,String mode,int fare){
  var leg=new TransitLegDto();leg.setSource(source);leg.setMode(mode);leg.setFareYen(fare);
  var row=new AiRouteResponse.TimelineItem();row.setDay(day);row.setTransit(leg);return row;
 }
 @Test void taxiFareIsReportedSeparatelyFromPublicTransit(){
  var response=new AiRouteResponse();
  response.setTimeline(List.of(row(1,"rail-network","JR 철도",300),row(1,"taxi","택시",5200),row(2,"taxi","택시",9800)));
  MobilePassCosts.apply(response,List.of(),id->null);
  var costs=response.getTransportCosts();
  assertEquals(300,costs.get("totalFareYen"));
  assertEquals(300,costs.get("knownOptimalFareYen"));
  assertEquals(2,costs.get("taxiLegCount"));
  assertEquals(15000,costs.get("taxiFareYen"));
  @SuppressWarnings("unchecked") var daily=(List<Map<String,Object>>)costs.get("dailyCosts");
  assertEquals(300,daily.get(0).get("regularFareYen"));assertEquals(5200,daily.get(0).get("taxiFareYen"));
  assertEquals(0,daily.get(1).get("regularFareYen"));assertEquals(9800,daily.get(1).get("taxiFareYen"));
  assertEquals(0,costs.get("unknownLegCount"));
 }
}
