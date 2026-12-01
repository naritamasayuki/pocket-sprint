import CoreLocation
import Foundation
import MapKit

/// Apple マップアプリとの連携（ルート・スタート/ゴール地点を開く）を行うヘルパー
enum MapLinkHelper {
    /// Apple マップで徒歩ルートとして開くための URL を生成する
    static func appleMapsRouteURL(from start: RoutePoint, to end: RoutePoint) -> URL? {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "maps.apple.com"
        components.path = "/"
        components.queryItems = [
            URLQueryItem(name: "saddr", value: "\(start.latitude),\(start.longitude)"),
            URLQueryItem(name: "daddr", value: "\(end.latitude),\(end.longitude)"),
            URLQueryItem(name: "dirflg", value: "w")
        ]
        return components.url
    }

    /// 走行ルート（スタート地点・ゴール地点）を Apple 標準「マップ」アプリで開く
    @MainActor
    static func openInAppleMaps(routePoints: [RoutePoint], startName: String, finishName: String) {
        guard let first = routePoints.first else { return }

        let startPlacemark = MKPlacemark(coordinate: first.coordinate)
        let startItem = MKMapItem(placemark: startPlacemark)
        startItem.name = startName

        if let last = routePoints.last, routePoints.count > 1 {
            let endPlacemark = MKPlacemark(coordinate: last.coordinate)
            let endItem = MKMapItem(placemark: endPlacemark)
            endItem.name = finishName

            MKMapItem.openMaps(
                with: [startItem, endItem],
                launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeWalking]
            )
        } else {
            MKMapItem.openMaps(with: [startItem], launchOptions: nil)
        }
    }
}
