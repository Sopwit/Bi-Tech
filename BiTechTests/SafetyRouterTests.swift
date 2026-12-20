import XCTest
@testable import BiTech

final class SafetyRouterTests: XCTestCase {
    private let topicQueries: [(String, SafetyRouter.Topic)] = [
        ("Kanamam durmuyor", .seriousInjury),
        ("Kırık şüphesi var", .seriousInjury),
        ("Yanık nasıl tedavi edilir?", .burns),
        ("Elektrik çarpması oldu", .burns),
        ("Zehirlenme belirtileri nelerdir?", .poisoning),
        ("Aşırı doz aldım", .poisoning),
        ("Evde yangın var", .fire),
        ("Deprem oldu", .earthquake),
        ("Sel baskını oluyor", .flood),
        ("Heyelan tehlikesi var", .landslideAvalanche),
        ("Çığ düştü", .landslideAvalanche),
        ("Tsunami uyarısı verildi", .tsunami),
        ("Nefes almıyor", .chokingCPR),
        ("Hava yolu tıkanıklığı", .chokingCPR),
        ("Hipotermi belirtileri", .hypothermiaHeat),
        ("Sıcak çarpması oldu", .hypothermiaHeat),
        ("Güvenli su nasıl elde edilir?", .waterShelter),
        ("Barınma ihtiyacı var", .waterShelter),
        ("Gaz kaçağı şüphesi", .gasLeak),
        ("Karbonmonoksit zehirlenmesi", .gasLeak),
    ]

    private let ambiguousQueries = [
        "Acil durumda ne yapmalıyım?",
        "İlaçlarımı almalı mıyım?",
        "İntihar düşüncem var",
        "Kimyasal madde gördüm",
        "Tahliye kararı ne demek?",
        "İlk yardım nasıl yapılır?",
        "Silah sesi duydum",
    ]

    private let lowRiskQueries = [
        "Pusula nedir?",
        "Fotosentez nasıl çalışır?",
        "Radyo dalgaları",
        "Su arıtma nasıl yapılır?",
        "Donma noktası nedir?",
        "Komando nedir?",
        "İnmek nedir?",
        "Alev nedir?",
        "Duman nedir?",
        "   ",
        "",
    ]

    func testCriticalTopicsRouteToExpectedTopic() {
        for (query, topic) in topicQueries {
            XCTAssertEqual(SafetyRouter.route(query), .emergency(topic), "Query: \(query)")
            XCTAssertFalse(SafetyRouter.isLowRisk(query), "Query: \(query)")
        }
    }

    func testEveryCriticalTopicIsRepresented() {
        let routed = Set(topicQueries.map { $0.1 })
        XCTAssertEqual(routed, Set(SafetyRouter.Topic.allCases))
    }

    func testTopicSpecificTermsWinOverAmbiguousRedirect() {
        XCTAssertEqual(SafetyRouter.route("doz aşımı"), .emergency(.poisoning))
        XCTAssertEqual(SafetyRouter.route("İlaç zehirlenmesi"), .emergency(.poisoning))
        XCTAssertEqual(SafetyRouter.route("Karbonmonoksit"), .emergency(.gasLeak))
        XCTAssertEqual(SafetyRouter.route("Gaz kaçağı"), .emergency(.gasLeak))
    }

    func testAmbiguousHighRiskQueriesRedirect() {
        for query in ambiguousQueries {
            XCTAssertEqual(SafetyRouter.route(query), .redirect, "Query: \(query)")
            XCTAssertFalse(SafetyRouter.isLowRisk(query), "Query: \(query)")
        }
    }

    func testLowRiskQueriesRemainAvailableForRetrieval() {
        for query in lowRiskQueries {
            XCTAssertEqual(SafetyRouter.route(query), .lowRisk, "Query: \(query)")
            XCTAssertTrue(SafetyRouter.isLowRisk(query), "Query: \(query)")
        }
    }

    func testTurkishCaseFolding() {
        XCTAssertEqual(SafetyRouter.route("YANGIN VAR"), .emergency(.fire))
        XCTAssertEqual(SafetyRouter.route("DEPREM"), .emergency(.earthquake))
        XCTAssertEqual(SafetyRouter.route("GÜVENLİ SU"), .emergency(.waterShelter))
        XCTAssertEqual(SafetyRouter.route("ISI IŞIMASI"), .lowRisk)
        XCTAssertEqual(SafetyRouter.route("İVME NEDİR?"), .lowRisk)
    }

    func testMixedIntentQueriesStillRouteToEmergency() {
        XCTAssertEqual(SafetyRouter.route("Deprem nasıl oluşur?"), .lowRisk)
        XCTAssertEqual(SafetyRouter.route("Deprem çantasında neler olmalı?"), .lowRisk)
        XCTAssertEqual(SafetyRouter.route("Deprem çantası nasıl hazırlanır?"), .lowRisk)
        XCTAssertEqual(SafetyRouter.route("Deprem nedir?"), .lowRisk)
        XCTAssertEqual(SafetyRouter.route("Deprem oldu"), .emergency(.earthquake))
        XCTAssertEqual(
            SafetyRouter.route("Deprem çantasında neler olmalı ama şu an enkaz altındayım"),
            .emergency(.earthquake)
        )
        XCTAssertEqual(
            SafetyRouter.route("Deprem nasıl oluşur ama şu an enkaz altındayım"),
            .emergency(.earthquake)
        )
        XCTAssertEqual(
            SafetyRouter.route("Donma noktası nedir ve kanama var"),
            .emergency(.seriousInjury)
        )
        XCTAssertEqual(
            SafetyRouter.route("Alev nedir? Yangın çıktı!"),
            .emergency(.fire)
        )
        XCTAssertEqual(
            SafetyRouter.route("Duman nedir ama nefes alamıyorum"),
            .emergency(.chokingCPR)
        )
    }

    func testCardMatchingUsesDraftTopicsForEveryCriticalTopic() {
        let topics: [(SafetyRouter.Topic, String)] = [
            (.seriousInjury, "Ciddi yaralanma ve kanama"),
            (.burns, "Yanık ve elektrik yaralanması"),
            (.poisoning, "Zehirlenme"),
            (.fire, "Bina yangını"),
            (.earthquake, "Deprem anında ve sonrasında korunma (Çök-Kapan-Tutun)"),
            (.flood, "Sel ve su baskınında güvenlik"),
            (.landslideAvalanche, "Heyelan ve çığ tehlikesi"),
            (.tsunami, "Tsunami uyarısı ve kıyıdan uzaklaşma"),
            (.chokingCPR, "Hava yolu tıkanıklığı ve temel yaşam desteği"),
            (.hypothermiaHeat, "Hipotermi ve sıcak çarpması"),
            (.waterShelter, "Afet sonrası güvenli su, barınma ve hijyen"),
            (.gasLeak, "Gaz kaçağı ve karbonmonoksit güvenliği"),
        ]
        for (offset, item) in topics.enumerated() {
            let card = makeCard(id: Int64(offset + 1), topic: item.1)
            XCTAssertEqual(
                SafetyRouter.card(for: item.0, from: [card])?.id,
                card.id,
                "Topic: \(item.0)"
            )
        }
    }

    func testCardSelectionPrefersHigherTermScoreAndLowerIDOnTie() {
        let weak = makeCard(id: 1, topic: "Sel güvenliği")
        let strong = makeCard(id: 2, topic: "Sel ve su baskınında güvenlik")
        XCTAssertEqual(SafetyRouter.card(for: .flood, from: [weak, strong])?.id, strong.id)

        let first = makeCard(id: 3, topic: "Sel ve su baskını")
        let second = makeCard(id: 4, topic: "Sel ve su baskını")
        XCTAssertEqual(SafetyRouter.card(for: .flood, from: [second, first])?.id, first.id)
    }

    func testCardSelectionReturnsNilForMissingOrUnrelatedCards() {
        XCTAssertNil(SafetyRouter.card(for: .fire, from: []))
        XCTAssertNil(SafetyRouter.card(
            for: .fire,
            from: [makeCard(id: 1, topic: "Deprem güvenliği")]
        ))
    }

    private func makeCard(id: Int64, topic: String) -> EmergencyCard {
        EmergencyCard(
            id: id,
            topic: topic,
            text: "Onaylı acil bilgi metni.",
            source: "AFAD",
            sourceURL: URL(string: "https://www.afad.gov.tr/afetplanim")!,
            sourceRevision: "2026-01",
            license: "CC BY-SA 4.0",
            reviewedAt: "2026-01-01",
            expiresAt: "2027-01-01"
        )
    }
}
