package com.travel.planner.util;

import com.travel.planner.entity.Place;

import java.util.regex.Pattern;

/**
 * 구글 긴급 수집으로 "관광 명소"에 섞여 들어오는, 여행지로 보기 어려운 곳을 거른다.
 * (실제 일정에 "히메지역 북쪽 광장 A", "거리 바닥 타일", "식품 직판장", "고카트 대여점"이 관광지로 들어갔다)
 */
public final class JunkPlaces {
    private JunkPlaces() {}

    /** 이름만 봐도 여행지가 아닌 곳: 역 앞 광장·출구, 바닥 타일, 슈퍼·직판장, 고카트, 주차장, 버스 터미널 승차장 */
    private static final Pattern JUNK_NAME = Pattern.compile(
            "駅前広場|駅広場|station (?:plaza|square)|station front|駅[北南東西]口?(?:.*広場)?$|駅北|駅南|역\\s*(?:앞|전|북쪽|남쪽|동쪽|서쪽)?\\s*광장|다목적\\s*광장|에키마에\\s*광장|시청\\s*광장|市役所前広場|후레아이\\s*광장|ふれあい広場|多目的広場|"
            + "fitness|フィットネス|피트니스|\\bgym\\b|station\\s+(?:north|south|east|west)|exchange square|"
            + "floor tiles?|tiles along|바닥 타일|"
            + "supermarket|farm[- ]fresh|直売所|농산물 직판|"
            + "\\bkart\\b|go-?kart|japankart|카트 대여|"
            + "parking|駐車場|주차장|"
            + "bus (?:stop|terminal) (?:no|platform)|のりば$|승차장$",
            Pattern.CASE_INSENSITIVE);

    /** 리뷰가 이보다 적은 관광지는 일정에 넣지 않는다 (리뷰 수를 모르면 거르지 않는다) */
    public static final int MIN_REVIEWS = 10;

    /** 이름만으로 여행지가 아닌 곳 (분류와 상관없이: "오카야마역 광장"이 공원 등 다른 분류로 들어와 있었다) */
    public static boolean junkName(Place p) {
        if (p == null || p.getName() == null) return false;
        if (JUNK_NAME.matcher(p.getName()).find()) return true;
        // 화면에 보이는 한국어 이름으로도 본다 (원래 이름이 "Okayama Station Square"면 한국어 이름 "오카야마역 광장"에서 걸린다)
        String shown = p.shownName();
        return shown != null && !shown.equals(p.getName()) && JUNK_NAME.matcher(shown).find();
    }

    public static boolean looksJunk(Place p) {
        if (p == null || p.getName() == null) return false;
        if (junkName(p)) return true;
        Integer reviews = p.getUserRatingCount();
        return reviews != null && reviews < MIN_REVIEWS;
    }

    /** 숙소 추천에서 뺄 곳: 사우나·스파만 하는 곳 (캡슐 호텔처럼 이름에 숙박 시설이 함께 있으면 둔다) */
    private static final Pattern SAUNA = Pattern.compile("sauna|사우나|サウナ|\\bspa\\b|스파|銭湯|목욕탕", Pattern.CASE_INSENSITIVE);
    private static final Pattern STAY = Pattern.compile("hotel|호텔|ホテル|inn\\b|旅館|료칸|capsule|캡슐|hostel|호스텔|宿", Pattern.CASE_INSENSITIVE);

    public static boolean saunaOnly(Place p) {
        if (p == null || p.getName() == null) return false;
        String n = p.getName();
        return SAUNA.matcher(n).find() && !STAY.matcher(n).find();
    }
}
