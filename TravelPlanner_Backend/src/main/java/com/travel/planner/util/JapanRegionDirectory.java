package com.travel.planner.util;
import com.travel.planner.entity.Region;
import java.util.Map;
import java.util.HashMap;
import java.util.Locale;
/** Exact known Japanese city/airport names; never guesses a region from an arbitrary substring. */
public final class JapanRegionDirectory {
    private static final Map<String, Region> KNOWN = new HashMap<>();
    static {
        register(Region.HOKKAIDO, "삿포로", "오타루", "하코다테", "아사히카와", "후라노");
        register(Region.TOHOKU, "센다이", "아오모리", "히로사키", "모리오카", "야마가타", "아이즈와카마쓰");
        register(Region.KANTO, "도쿄", "요코하마", "가마쿠라", "닛코", "가와고에", "지바");
        register(Region.CHUBU, "나고야", "가나자와", "다카야마", "마쓰모토", "시즈오카", "니가타");
        register(Region.KANSAI, "오사카", "교토", "고베", "나라", "히메지", "와카야마");
        register(Region.CHUGOKU, "히로시마", "오카야마", "구라시키", "돗토리", "마쓰에", "시모노세키");
        register(Region.SHIKOKU, "마쓰야마", "다카마쓰", "고치", "도쿠시마", "나루토");
        register(Region.KYUSHU, "후쿠오카", "나가사키", "구마모토", "벳푸", "가고시마");
        register(Region.OKINAWA, "나하", "이시가키", "미야코지마", "나고", "오키나와");
        // 도시 표(JapanCities)에는 있지만 위 목록에 없던 곳과 흔히 쓰는 다른 이름 (예: 유후인 = DB 의 "유후시")
        register(Region.KANTO, "하코네", "에노시마");
        register(Region.CHUBU, "가와구치코", "가루이자와", "하마마쓰", "누마즈", "아타미", "후지노미야");
        register(Region.KYUSHU, "기타큐슈", "유후시", "유후인", "유후", "오이타");
        register(Region.HOKKAIDO, "비에이", "비에이조", "노보리베쓰");
        register(Region.HOKKAIDO, "도야코", "니세코", "지토세", "오비히로", "구시로", "아바시리");
        // 장기·전국 투어용으로 도시 표에 더한 도시
        register(Region.KANSAI, "우지", "시라하마", "다나베", "오쓰", "히코네", "나가하마", "미야즈", "도요오카", "이세", "도바", "아스카", "요시노", "사카이", "아와지");
        register(Region.KANTO, "지치부", "사이타마", "구사쓰", "미나카미", "시부카와", "다카사키", "나리타", "가모가와", "가와사키", "요코스카", "오다와라", "미토", "우쓰노미야", "나스");
        register(Region.CHUBU, "고텐바", "슈젠지", "이토", "시모다", "고후", "시라카와고", "게로", "기후", "이누야마", "나가노", "하쿠바", "도야마", "다테야마", "유자와", "사도", "후쿠이", "가가");
        register(Region.CHUGOKU, "미야지마", "오노미치", "구레", "이와쿠니", "하기", "요나고", "이즈모", "쓰와노");
        register(Region.SHIKOKU, "고토히라", "나오시마", "쇼도시마", "미요시", "우와지마", "이마바리", "시만토");
        register(Region.KYUSHU, "다자이후", "이토시마", "야나가와", "사세보", "시마바라", "운젠", "아소", "아마쿠사", "미야자키", "다카치호", "니치난", "기리시마", "이부스키", "야쿠시마", "사가", "가라쓰", "다케오", "우레시노");
        register(Region.TOHOKU, "마쓰시마", "하치노헤", "도와다", "히라이즈미", "아키타", "가쿠노다테", "오바나자와", "후쿠시마");
        register(Region.HOKKAIDO, "샤리", "왓카나이");
        register(Region.HOKKAIDO, "신치토세공항", "하코다테공항", "아사히카와공항", "CTS", "HKD", "AKJ");
        register(Region.TOHOKU, "센다이공항", "아오모리공항", "하나마키공항", "쇼나이공항", "후쿠시마공항", "SDJ", "AOJ", "HNA", "SYO", "FKS");
        register(Region.KANTO, "하네다공항", "도쿄국제공항(하네다)", "나리타국제공항", "이바라키공항", "HND", "NRT", "IBR", "도쿄도", "東京", "Tokyo", "치바");
        register(Region.CHUBU, "중부국제공항(센트레아)", "중부국제공항", "주부센트레아국제공항", "코마츠공항", "고마쓰공항", "도야마공항", "신슈마쓰모토공항", "시즈오카공항", "니가타공항", "NGO", "KMQ", "TOY", "MMJ", "FSZ", "KIJ");
        register(Region.KANSAI, "간사이국제공항", "고베공항", "오사카국제공항(이타미)", "이타미공항", "KIX", "UKB", "ITM");
        register(Region.CHUGOKU, "히로시마공항", "오카야마공항", "요나고공항", "이즈모공항", "야마구치우베공항", "HIJ", "OKJ", "YGJ", "IZO", "UBJ");
        register(Region.SHIKOKU, "마쓰야마공항", "타카마츠공항", "다카마쓰공항", "고치공항", "도쿠시마공항", "MYJ", "TAK", "KCZ", "TKS");
        register(Region.KYUSHU, "후쿠오카공항", "기타큐슈공항", "나가사키공항", "구마모토공항", "오이타공항", "사가공항", "미야자키공항", "가고시마공항", "FUK", "KKJ", "NGS", "KMJ", "OIT", "HSG", "KMI", "KOJ");
        register(Region.OKINAWA, "나하공항", "이시가키공항", "시모지시마공항", "미야코공항", "OKA", "ISG", "SHI", "MMY");
    }
    private static String normalize(String name) {
        return name == null ? "" : name.replaceAll("\\s+", "").toLowerCase(Locale.ROOT);
    }
    private static void register(Region region, String... names) {
        for (String name : names) KNOWN.put(normalize(name), region);
    }
    public static Region find(String name) { return KNOWN.get(normalize(name)); }
    private JapanRegionDirectory() {}
}
