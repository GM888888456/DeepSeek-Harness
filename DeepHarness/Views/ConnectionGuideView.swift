import SwiftUI
import UIKit

/// In-app connection guides. Mirrors the release-note redesign: steps are
/// presented as cards, with a tips block and a FAQ block for each method
/// ("Same Wi-Fi" and "Tailscale").
struct ConnectionGuideView: View {
    private enum Method: String, CaseIterable, Identifiable {
        case wifi, tailscale
        var id: String { rawValue }
    }

    @Environment(\.dismiss) private var dismiss
    @State private var method: Method = .wifi

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Picker("guide.method", selection: $method) {
                        ForEach(Method.allCases) { item in
                            Text(verbatim: localizedMethod(item))
                                .tag(item)
                        }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal)

                    Group {
                        switch method {
                        case .wifi: wifiGuide
                        case .tailscale: tailscaleGuide
                        }
                    }
                    .padding(.horizontal)
                }
                .padding(.vertical)
            }
            .navigationTitle("guide.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("common.done") { dismiss() }
                }
            }
        }
    }

    private func localizedMethod(_ method: Method) -> String {
        switch method {
        case .wifi: return String(localized: "guide.wifi")
        case .tailscale: return String(localized: "guide.tailscale")
        }
    }

    // MARK: - Same Wi-Fi

    private var wifiGuide: some View {
        VStack(alignment: .leading, spacing: 12) {
            GuideCard(number: 1,
                      title: String(localized: "guide.wifi.s1.title"),
                      detail: String(localized: "guide.wifi.s1.body"))
            GuideCard(number: 2,
                      title: String(localized: "guide.wifi.s2.title"),
                      detail: String(localized: "guide.wifi.s2.body"))
            GuideCard(number: 3,
                      title: String(localized: "guide.wifi.s3.title"),
                      detail: String(localized: "guide.wifi.s3.body"))
            GuideCard(number: 4,
                      title: String(localized: "guide.wifi.s4.title"),
                      detail: String(localized: "guide.wifi.s4.body"))

            TipCard(text: String(localized: "guide.wifi.tip"))

            GuideSectionHeader(title: String(localized: "guide.faq"))
            FAQItem(question: String(localized: "guide.wifi.faq1.q"),
                    answer: String(localized: "guide.wifi.faq1.a"))
            FAQItem(question: String(localized: "guide.wifi.faq2.q"),
                    answer: String(localized: "guide.wifi.faq2.a"))
        }
    }

    // MARK: - Tailscale

    private var tailscaleGuide: some View {
        VStack(alignment: .leading, spacing: 12) {
            GuideCard(number: 1,
                      title: String(localized: "guide.tailscale.s1.title"),
                      detail: String(localized: "guide.tailscale.s1.body"))
            GuideCard(number: 2,
                      title: String(localized: "guide.tailscale.s2.title"),
                      detail: String(localized: "guide.tailscale.s2.body"))
            GuideCard(number: 3,
                      title: String(localized: "guide.tailscale.s3.title"),
                      detail: String(localized: "guide.tailscale.s3.body"))

            TipCard(text: String(localized: "guide.tailscale.tip"))

            GuideSectionHeader(title: String(localized: "guide.faq"))
            FAQItem(question: String(localized: "guide.tailscale.faq1.q"),
                    answer: String(localized: "guide.tailscale.faq1.a"))
        }
    }
}

// MARK: - Guide components

private struct GuideCard: View {
    let number: Int
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(verbatim: "\(number)")
                .font(.subheadline.bold())
                .foregroundStyle(.white)
                .frame(width: 26, height: 26)
                .background { Circle().fill(Color.accentColor) }

            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: title)
                    .font(.body.weight(.semibold))
                Text(verbatim: detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(UIColor.secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 12))
    }
}

private struct TipCard: View {
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "lightbulb.fill")
                .foregroundStyle(.yellow)
            Text(verbatim: text)
                .font(.footnote)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(UIColor.secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 12))
    }
}

private struct GuideSectionHeader: View {
    let title: String

    var body: some View {
        Text(verbatim: title)
            .font(.headline)
            .padding(.top, 6)
    }
}

private struct FAQItem: View {
    let question: String
    let answer: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: question)
                .font(.subheadline.weight(.semibold))
            Text(verbatim: answer)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(UIColor.secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 12))
    }
}