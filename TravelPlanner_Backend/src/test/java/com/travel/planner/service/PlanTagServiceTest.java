package com.travel.planner.service;

import com.travel.planner.entity.Itinerary;
import com.travel.planner.entity.Place;
import com.travel.planner.entity.Plan;
import com.travel.planner.entity.User;
import com.travel.planner.repository.PlanRepository;
import org.junit.jupiter.api.Test;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.web.server.ResponseStatusException;

import java.lang.reflect.Proxy;
import java.util.*;

import static org.junit.jupiter.api.Assertions.*;

class PlanTagServiceTest {

    /** DB 대신 plan_id → tags_json 을 메모리에 둔다 */
    static class FakeJdbc extends JdbcTemplate {
        final Map<Long, String> rows = new HashMap<>();
        boolean tableFails;

        @Override public void execute(String sql) {
            if (tableFails) throw new IllegalStateException("no metadata db");
            assertTrue(sql.startsWith("CREATE TABLE IF NOT EXISTS test_planner_app_metadata.plan_tag"));
        }

        @Override public int update(String sql, Object... args) {
            if (sql.startsWith("INSERT")) rows.put((Long) args[0], (String) args[1]);
            else if (sql.startsWith("DELETE")) rows.remove((Long) args[0]);
            return 1;
        }

        @Override @SuppressWarnings("unchecked")
        public <T> List<T> queryForList(String sql, Class<T> type, Object... args) {
            String row = rows.get((Long) args[0]);
            return row == null ? List.of() : List.of((T) row);
        }
    }

    static PlanRepository repo(Plan plan) {
        return (PlanRepository) Proxy.newProxyInstance(PlanRepository.class.getClassLoader(), new Class[]{PlanRepository.class},
                (proxy, method, args) -> switch (method.getName()) {
                    case "findById" -> Objects.equals(args[0], plan.getId()) ? Optional.of(plan) : Optional.empty();
                    case "toString" -> "repo";
                    case "hashCode" -> 1;
                    case "equals" -> proxy == args[0];
                    default -> throw new UnsupportedOperationException(method.getName());
                });
    }

    static Plan plan(long id, String owner) {
        Plan p = new Plan();
        p.setId(id);
        User u = new User();
        u.setEmail(owner);
        p.setUser(u);
        return p;
    }

    @Test
    void cleanTrimsDeduplicatesAndLimits() {
        assertEquals(List.of("힐링", "가족여행"), PlanTagService.clean(Arrays.asList(" #힐링 ", "힐링", "", null, "가족여행")));
        assertEquals("열두글자를넘는아주긴태그", PlanTagService.clean(List.of("열두글자를넘는아주긴태그이름")).getFirst());
        List<String> many = new ArrayList<>();
        for (int i = 0; i < 15; i++) many.add("태그" + i);
        assertEquals(PlanTagService.MAX_TAGS, PlanTagService.clean(many).size());
    }

    @Test
    void neverEditedPlanHasNoTagsAndSavedListComesBack() {
        FakeJdbc jdbc = new FakeJdbc();
        PlanTagService service = new PlanTagService(jdbc, repo(plan(7, "me@x.com")));
        assertTrue(service.tags(7L).isEmpty(), "고친 적 없으면 앱이 테마를 기본 태그로 쓴다");
        assertEquals(List.of("온천", "졸업여행"), service.replace("me@x.com", 7L, List.of("온천", "졸업여행")));
        assertEquals(List.of("온천", "졸업여행"), service.tags(7L).orElseThrow());
        service.replace("me@x.com", 7L, List.of());
        assertEquals(List.of(), service.tags(7L).orElseThrow(), "모두 지우면 빈 목록으로 남는다");
        service.remove(7L);
        assertTrue(service.tags(7L).isEmpty());
    }

    @Test
    void otherUsersPlanCannotBeTagged() {
        PlanTagService service = new PlanTagService(new FakeJdbc(), repo(plan(7, "owner@x.com")));
        assertThrows(ResponseStatusException.class, () -> service.replace("other@x.com", 7L, List.of("힐링")));
        assertThrows(ResponseStatusException.class, () -> service.replace("owner@x.com", 8L, List.of("힐링")));
    }

    @Test
    void missingMetadataDatabaseDoesNotBreakTheList() {
        FakeJdbc jdbc = new FakeJdbc();
        jdbc.tableFails = true;
        PlanTagService service = new PlanTagService(jdbc, repo(plan(7, "me@x.com")));
        assertTrue(service.tags(7L).isEmpty());
        assertThrows(ResponseStatusException.class, () -> service.replace("me@x.com", 7L, List.of("힐링")));
    }

    @Test
    void coverIsTheFirstSightNotTheAirportHotelOrRestaurant() {
        Plan p = plan(1, "me@x.com");
        p.addItinerary(item(place("AIRPORT_KIX_000001", "교통", "간사이 국제공항")));
        p.addItinerary(item(place("ChIJhotel_0000001", "숙소", "호텔")));
        p.addItinerary(item(place("ChIJfood_00000001", "식음", "라멘집")));
        p.addItinerary(item(place("ChIJsight_0000001", "관광", "오사카성")));
        assertEquals("ChIJsight_0000001", SavedPlanQueryService.coverPlaceId(p));

        Plan onlyFood = plan(2, "me@x.com");
        onlyFood.addItinerary(item(place("ChIJfood_00000001", "식음", "라멘집")));
        assertEquals("ChIJfood_00000001", SavedPlanQueryService.coverPlaceId(onlyFood), "관광지가 없으면 다른 장소라도");
        assertNull(SavedPlanQueryService.coverPlaceId(plan(3, "me@x.com")));
    }

    static Place place(String id, String category, String name) {
        Place p = new Place();
        p.setPlaceId(id);
        p.setCategory(category);
        p.setName(name);
        return p;
    }

    static Itinerary item(Place place) {
        Itinerary i = new Itinerary();
        i.setPlace(place);
        return i;
    }
}
