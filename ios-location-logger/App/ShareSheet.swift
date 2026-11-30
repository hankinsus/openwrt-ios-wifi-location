import SwiftUI
import UIKit

/// 系统分享面板。部署目标是 iOS 15，不用 iOS 16 才有的 ShareLink。
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
