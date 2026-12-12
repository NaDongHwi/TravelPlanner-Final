package com.travel.planner.util;
import com.travel.planner.entity.Region;
import org.junit.jupiter.api.Test;
import static org.junit.jupiter.api.Assertions.*;

/** 도시 표에 있는 도시는 모두 구글 조회 없이 권역을 안다 (유후인처럼 다른 이름으로 입력해도) */
class JapanRegionDirectoryAliasTest {
 @Test void yufuinIsKyushuUnderEitherName(){
  assertEquals(Region.KYUSHU,JapanRegionDirectory.find("유후인"));
  assertEquals(Region.KYUSHU,JapanRegionDirectory.find("유후시"));
 }
 @Test void everyCityInTheCityTableHasARegion(){
  for(String name:JapanCities.CITIES.keySet())
   assertNotNull(JapanRegionDirectory.find(name)!=null?JapanRegionDirectory.find(name):JapanRegionDirectory.find(name.replaceAll("시$","")),name);
 }
}
