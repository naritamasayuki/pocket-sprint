import Foundation

/// おすすめトレーニング用品カテゴリ
struct SprintGearRecommendation: Identifiable {
    let id: String
    let titleKey: String.LocalizationValue
    let subtitleKey: String.LocalizationValue
    let searchKeywordKey: String.LocalizationValue
    let systemImage: String
}

/// Amazon アソシエイトの安全な検索URL生成ヘルパー
enum AffiliateHelper {
    /// 共通 Amazon アソシエイト ID
    static let amazonAssociateTag = "shirokumacamp-22"

    /// ロケールに応じた Amazon 検索URLを生成する
    static func amazonSearchURL(keyword: String, locale: Locale = .current) -> URL? {
        let isJapan = locale.region?.identifier == "JP" || locale.language.languageCode?.identifier == "ja"
        var components = URLComponents()
        components.scheme = "https"
        components.host = isJapan ? "www.amazon.co.jp" : "www.amazon.com"
        components.path = "/s"

        var queryItems = [URLQueryItem(name: "k", value: keyword)]
        if isJapan {
            queryItems.append(URLQueryItem(name: "tag", value: amazonAssociateTag))
        }
        components.queryItems = queryItems
        return components.url
    }

    /// 走行タイプに応じたおすすめギア一覧を返す
    static func recommendations(for profile: SprintRunnerProfile) -> [SprintGearRecommendation] {
        let agility = SprintGearRecommendation(
            id: "agility",
            titleKey: "gear_agility_title",
            subtitleKey: "gear_agility_subtitle",
            searchKeywordKey: "gear_agility_keyword",
            systemImage: "figure.run"
        )
        let spikes = SprintGearRecommendation(
            id: "spikes",
            titleKey: "gear_spikes_title",
            subtitleKey: "gear_spikes_subtitle",
            searchKeywordKey: "gear_spikes_keyword",
            systemImage: "shoe.2.fill"
        )
        let pocketBelt = SprintGearRecommendation(
            id: "belt",
            titleKey: "gear_belt_title",
            subtitleKey: "gear_belt_subtitle",
            searchKeywordKey: "gear_belt_keyword",
            systemImage: "iphone.gen3"
        )

        switch profile {
        case .explosiveStart:
            return [spikes, pocketBelt, agility]
        case .strongAcceleration:
            return [agility, spikes, pocketBelt]
        case .highEndurance, .balanced:
            return [pocketBelt, agility, spikes]
        }
    }
}
