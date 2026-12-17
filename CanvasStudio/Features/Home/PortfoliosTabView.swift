import SwiftUI

/// The Portfolio tab: CanvasStudio's portfolios (built with "Add to Portfolio" on the canvas),
/// shown with the same cards as the Studio screen and opened in the same Portfolio detail sheet
/// (entries, delete, PDF export).
struct PortfoliosTabView: View {
    @EnvironmentObject private var store: StudioStore
    @State private var portfolioDetail: Portfolio?
    @EnvironmentObject private var router: AppRouter

    private let columns = [GridItem(.adaptive(minimum: 260, maximum: 320), spacing: 22, alignment: .top)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                titleBlock

                if store.data.portfolios.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(spacing: 14) {
                            Image(systemName: "rectangle.stack.badge.plus")
                                .font(.system(size: 24))
                                .foregroundStyle(Theme.dustyMauve)
                            Text("Open a project canvas and tap Add to Portfolio to start a portfolio.")
                                .font(.system(size: 15))
                                .foregroundStyle(Theme.inkSecondary)
                        }
                        Button { router.select(.studio) } label: {
                            Label("Go to Studio", systemImage: "square.grid.2x2")
                        }
                        .buttonStyle(PrimaryButtonStyle(compact: true))
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                } else {
                    LazyVGrid(columns: columns, alignment: .leading, spacing: 22) {
                        ForEach(store.data.portfolios) { portfolio in
                            Button { portfolioDetail = portfolio } label: {
                                VStack(alignment: .leading, spacing: 10) {
                                    AppImage(ref: portfolio.entries.last?.image ?? portfolio.template.preview, contentMode: .fill)
                                        .frame(height: 170)
                                        .frame(maxWidth: .infinity)
                                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                    Text(portfolio.name)
                                        .font(.system(size: 18, weight: .semibold))
                                        .foregroundStyle(Theme.ink)
                                        .lineLimit(1)
                                    Text("\(portfolio.template.rawValue) · Updated \(portfolio.updatedAt.relativeText)")
                                        .font(.system(size: 13))
                                        .foregroundStyle(Theme.inkSecondary)
                                }
                                .padding(14)
                                .background(Theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Theme.border))
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(.horizontal, 44)
            .padding(.top, 40)
            .padding(.bottom, 40)
        }
        .background(Theme.background.ignoresSafeArea())
        .sheet(item: $portfolioDetail) { portfolio in
            PortfolioDetailSheet(portfolioID: portfolio.id)
        }
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                Image(systemName: "book.closed")
                    .font(.system(size: 28, weight: .light))
                    .foregroundStyle(Theme.primary)
                Text("Portfolio")
                    .font(.editorial(46, weight: .bold))
                    .foregroundStyle(Theme.ink)
            }
            Text("Every frame you add with Add to Portfolio, ready to review and export as PDF.")
                .font(.system(size: 18))
                .foregroundStyle(Theme.inkSecondary)
        }
    }
}
