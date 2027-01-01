package com.onharu.app

/**
 * 입출금·결제 알림을 읽을 금융사 공식 앱. Play 스토어에서 앱 이름과 개발사를 확인한 앱만 넣는다.
 *
 * 문자 앱과 메신저에는 다른 사람과 나눈 대화가 있고, 포털 앱에는 금융과 상관없는 알림이 섞이므로 넣지 않는다.
 */
object FinanceApps {
    /** 종류별 앱. 패키지 이름과 화면에 보여 줄 이름이다. */
    private val groups = linkedMapOf(
        "은행" to linkedMapOf(
            "nh.smart.banking" to "NH스마트뱅킹",
            "com.nonghyup.nhallonebank" to "NH올원뱅크",
            "nh.smart.nhcok" to "NH콕뱅크",
            // 지금은 Play 스토어에 없다. 이미 설치한 사용자를 위해 남긴다.
            "com.nh.mobilenoti" to "NH스마트알림",
            "com.kakaobank.channel" to "카카오뱅크",
            "com.shinhan.sbanking" to "신한 슈퍼SOL",
            "com.kbstar.kbbank" to "KB스타뱅킹",
            // 지금은 Play 스토어에 없다. 이미 설치한 사용자를 위해 남긴다.
            "com.kbstar.starpush" to "KB스타알림",
            "com.wooribank.smart.npib" to "우리WON뱅킹",
            "com.hanabank.oqf" to "하나원큐",
            "com.kebhana.hanapush" to "하나원큐(구)",
            "com.ibk.android.ionebank" to "IBK기업은행 i-ONE Bank",
            "com.kbankwith.smartbank" to "케이뱅크",
            "com.scbank.ma30" to "SC제일은행",
            "com.suhyup.psmb" to "수협 파트너뱅크",
            "com.suhyup.pesmb" to "수협 헤이뱅크",
            "com.smg.spbs" to "MG더뱅킹",
            "kr.co.cu.onbank" to "신협 온뱅크",
            "com.epost.psf.sdsi" to "우체국뱅킹",
            "kr.co.busanbank.mbp" to "BNK부산은행",
            "kr.co.bnkbank.push.customer" to "BNK부산은행 푸시알림",
            "com.knb.psb" to "BNK경남은행",
            "com.knb.bsp" to "BNK경남은행 모바일알림",
            "kr.co.dgb.dgbm" to "iM뱅크",
            "com.kjbank.asb.pbanking" to "광주은행",
            "kr.co.jbbank.privatebank" to "전북은행",
            "com.jejubank.smartnew" to "제주은행",
        ),
        "카드" to linkedMapOf(
            "com.shcard.smartpay" to "신한 SOL페이",
            "net.ib.android.smcard" to "모니모(삼성카드)",
            "com.hyundaicard.appcard" to "현대카드",
            "com.kbcard.cxh.appcard" to "KB Pay",
            "com.lcacApp" to "디지로카(롯데카드)",
            "com.hanaskcard.paycla" to "하나Pay",
            "kr.co.hanamembers.hmscustomer" to "하나머니(트래블로그)",
            "com.wooricard.smartapp" to "우리WON카드",
            "nh.smart.nhallonepay" to "NH pay",
            "kvp.jjy.MispAndroid320" to "페이북(BC카드)",
        ),
        "간편결제" to linkedMapOf(
            "viva.republica.toss" to "토스",
            "com.kakaopay.app" to "카카오페이",
            "com.naverfin.payapp" to "네이버페이",
            "com.nhnent.payapp" to "PAYCO",
            "com.epost.psf.ss" to "우체국페이",
        ),
        "증권" to linkedMapOf(
            "com.miraeasset.trade" to "미래에셋증권",
            "com.samsungpop.android.mpop" to "삼성증권 mPOP",
            "com.kiwoom.heromts" to "키움증권 영웅문S#",
            "com.truefriend.neosmartarenewal" to "한국투자증권",
            "com.truefriend.ministock" to "미니스탁",
            "com.kbsec.mts.iplustarngm2" to "KB증권 M-able",
            "com.wooriwm.txsmart" to "나무증권",
            "com.wooriwm.mugsmart" to "NH투자증권 N2",
            "com.shinhaninvest.nsmts" to "신한 SOL증권",
            "com.daishin" to "대신증권 CYBOS Touch",
            "com.daishin.creon" to "대신증권 크레온",
            "com.hanasec.pro" to "하나증권V",
            "com.yuanta.tradars" to "유안타증권",
            "com.imeritz.smartmeritz" to "메리츠증권",
            "plus.steps.sapp" to "한화투자증권",
            "com.wooriib.wonmts" to "우리투자증권",
            "com.hiib.android.imhim" to "iM증권",
            "com.ibks.ione.mts" to "IBK투자증권",
        ),
    )

    private val names = groups.values.flatMap { it.entries }.associate { it.key to it.value }

    /** 읽는 앱이 아니면 null 이다. */
    fun nameOf(packageName: String): String? = names[packageName]

    /** 사용자에게 보여 줄 종류별 앱 이름. */
    fun namesByGroup(): Map<String, List<String>> = groups.mapValues { it.value.values.toList() }
}
