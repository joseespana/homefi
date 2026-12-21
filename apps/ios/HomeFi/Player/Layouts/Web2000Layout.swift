import SwiftUI

// WEB2000: a charcoal web player with tabs, grey boxes and green progress, circa 2000.

private enum Web {
    static let green = Color(playerHex: 0x8CC63F)
    static let darkGreen = Color(playerHex: 0x5E8F1E)
    static let panel = Color(playerHex: 0xF2F2F2)
}

struct Web2000Layout: View {
    @Environment(PlayerController.self) private var player
    @State private var tab = 0

    var body: some View {
        let item = player.current
        VStack(spacing: 0) {
            // tabs on the charcoal header
            HStack(spacing: 4) {
                ForEach(Array([String(localized: "playing", table: "Player"), String(localized: "up next", table: "Player")].enumerated()), id: \.offset) { i, title in
                    let selected = tab == i
                    Button { Haptics.selection(); tab = i } label: {
                        Text(title).font(.system(size: 14, weight: .bold))
                            .foregroundStyle(selected ? Color(playerHex: 0x3A3A3A) : Color(playerHex: 0xDADADA))
                            .padding(.horizontal, 18).padding(.vertical, 8)
                            .background(
                                LinearGradient(colors: selected ? [Color(playerHex: 0xF4F4F4), Color(playerHex: 0xD9D9D9)] : [Color(playerHex: 0x6A6A6E), Color(playerHex: 0x525256)], startPoint: .top, endPoint: .bottom),
                                in: UnevenRoundedRectangle(topLeadingRadius: 10, topTrailingRadius: 10)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? [.isSelected] : [])
                }
                Spacer()
            }
            VStack(spacing: 8) {
                if tab == 0 {
                    WebBox(title: String(localized: "playing", table: "Player")) {
                        VStack(spacing: 4) {
                            SquareCover(item: item, radius: 4).frame(maxHeight: .infinity)
                            Spacer().frame(height: 4)
                            Text(item?.title ?? "").font(.system(size: 17, weight: .bold)).foregroundStyle(Color(playerHex: 0x222222)).lineLimit(1)
                            PlayerNames(artist: item?.artist ?? "").font(.system(size: 13)).foregroundStyle(Color(playerHex: 0x555555))
                            if let q = item?.quality, !q.isEmpty {
                                Text(q).font(.system(size: 12, weight: .bold)).foregroundStyle(Web.darkGreen)
                            }
                        }
                        .padding(10)
                    }
                } else {
                    WebBox(title: String(localized: "up next", table: "Player")) { WebQueue() }
                }
                HStack(spacing: 6) {
                    Text(PlayerClock.text(player.positionMs)).font(.system(size: 11)).foregroundStyle(Color(playerHex: 0x444444))
                    SeekArea { f, size in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color(playerHex: 0xB5B5B5))
                            Capsule().fill(Web.green).frame(width: size.width * f)
                        }
                        .frame(height: 8).frame(maxHeight: .infinity)
                    }
                    .frame(height: 24)
                    Text(PlayerClock.text(player.durationMs)).font(.system(size: 11)).foregroundStyle(Color(playerHex: 0x444444))
                }
                HStack(spacing: 8) {
                    if let extras = player as ShuffleRepeatControlling? {
                        WebButton(symbol: "shuffle", label: "Shuffle", size: 36, on: extras.isShuffled, action: extras.toggleShuffle)
                    }
                    WebButton(symbol: "backward.fill", label: "Previous", size: 44) { player.previous() }
                    WebButton(symbol: player.playSymbol, label: player.isPlaying ? "Pause" : "Play", size: 60, on: true) { player.toggle() }
                    WebButton(symbol: "forward.fill", label: "Next", size: 44) { player.next() }
                    if let extras = player as ShuffleRepeatControlling? {
                        WebButton(symbol: extras.repeatMode == .one ? "repeat.1" : "repeat", label: "Repeat", size: 36, on: extras.repeatMode != .off, action: extras.cycleRepeat)
                    }
                }
            }
            .padding(8)
            .frame(maxHeight: .infinity)
            .background(Color(playerHex: 0xD9D9D9))
            Spacer().frame(height: 8)
        }
    }
}

private struct WebBox<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) {
            Text(title).font(.system(size: 13, weight: .bold)).foregroundStyle(.white)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(LinearGradient(colors: [Color(playerHex: 0xA8A8A8), Color(playerHex: 0x8E8E8E)], startPoint: .top, endPoint: .bottom))
            content.frame(maxHeight: .infinity)
        }
        .background(Web.panel)
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .frame(maxHeight: .infinity)
    }
}

private struct WebQueue: View {
    @Environment(PlayerController.self) private var player

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(Array(player.queue.enumerated()), id: \.element.id) { i, e in
                    HStack(spacing: 0) {
                        Text("\(i + 1)").font(.system(size: 13, weight: .bold)).foregroundStyle(Color(playerHex: 0x777777)).frame(width: 26, alignment: .leading)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(e.title).font(.system(size: 14, weight: .bold)).foregroundStyle(Color(playerHex: 0x222222)).lineLimit(1)
                            Text(e.artist).font(.system(size: 12)).foregroundStyle(Color(playerHex: 0x666666)).lineLimit(1)
                        }
                        Spacer(minLength: 8)
                        Image(systemName: "play.fill").font(.system(size: 11)).foregroundStyle(Color(playerHex: 0x6A6A6A))
                            .frame(width: 26, height: 26)
                            .overlay(Circle().strokeBorder(Color(playerHex: 0x8A8A8A), lineWidth: 1.5))
                    }
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(i == player.index ? Color(playerHex: 0xE4F1D2) : .clear)
                    .contentShape(Rectangle())
                    .onTapGesture { Haptics.tap(); player.skip(to: i) }
                }
            }
            .padding(.vertical, 4)
        }
    }
}

private struct WebButton: View {
    let symbol: String
    let label: LocalizedStringKey
    let size: CGFloat
    var on = false
    let action: () -> Void

    var body: some View {
        SymbolButton(symbol: symbol, label: label, size: size, ink: on ? Web.darkGreen : Color(playerHex: 0x555555), glyphScale: 0.45, face: {
            Circle().fill(LinearGradient(colors: [Color(playerHex: 0xFAFAFA), Color(playerHex: 0xCFCFCF)], startPoint: .top, endPoint: .bottom))
                .overlay(Circle().strokeBorder(on ? Web.green : Color(playerHex: 0x8A8A8A), lineWidth: 1.5))
        }, action: action)
    }
}
