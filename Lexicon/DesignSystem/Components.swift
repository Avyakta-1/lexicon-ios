import SwiftUI

public struct POSBadge: View {
    public let pos: PartOfSpeech
    public var compact: Bool = false

    public init(_ pos: PartOfSpeech, compact: Bool = false) {
        self.pos = pos
        self.compact = compact
    }

    public var body: some View {
        Text(compact ? pos.shortLabel : pos.displayName)
            .font(compact ? .caption2.weight(.semibold) : .caption.weight(.semibold))
            .textCase(compact ? .none : .uppercase)
            .tracking(compact ? 0 : 0.6)
            .foregroundStyle(LexiconTheme.posColor(pos))
            .padding(.horizontal, compact ? 6 : 8)
            .padding(.vertical, compact ? 2 : 3)
            .background(
                Capsule()
                    .fill(LexiconTheme.posColor(pos).opacity(0.11))
            )
            .accessibilityLabel(pos.displayName)
    }
}

public struct AudioPronunciationButton: View {
    public let word: String
    public let accent: PronunciationAccent
    public var compact: Bool = false
    @Environment(SpeechService.self) private var speech
    @Environment(AppSettings.self) private var settings

    public var body: some View {
        let speakingThis = speech.isSpeaking && speech.activeWord == word
        Button {
            Haptics.light(enabled: settings.hapticsEnabled)
            speech.speak(
                word,
                accent: accent,
                preferredVoiceID: settings.preferredVoiceID,
                rate: settings.speechRatePreset
            )
        } label: {
            Group {
                if compact {
                    Image(systemName: speakingThis ? "speaker.wave.3.fill" : "speaker.wave.2")
                        .font(.subheadline.weight(.medium))
                        .frame(width: 34, height: 34)
                } else {
                    Label(speakingThis ? "Playing" : "Listen (\(accent.rawValue))",
                          systemImage: speakingThis ? "speaker.wave.3.fill" : "speaker.wave.2.fill")
                        .font(.subheadline.weight(.medium))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                }
            }
            .foregroundStyle(speakingThis ? Color.white : LexiconTheme.accent)
            .background(
                Capsule()
                    .fill(speakingThis ? LexiconTheme.accent : LexiconTheme.accent.opacity(0.10))
            )
            .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Pronounce \(word) in \(accent.label)")
        .accessibilityHint("Uses on-device speech synthesis")
    }
}

public struct WordRowView: View {
    public let summary: WordSummary
    public var showMatchBadge: Bool = false
    @Environment(AppSettings.self) private var settings

    public var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(summary.word)
                    .font(LexiconTheme.headwordTitleFont(useSerif: settings.useSerifHeadwords))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                POSBadge(summary.primaryPOS, compact: true)

                if let ipa = summary.preferredIPA(for: settings.accent) {
                    Text(ipa)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)
            }

            Text(summary.primaryDefinition)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)

            if showMatchBadge, let label = summary.matchReason?.label {
                Text(label)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(LexiconTheme.accent)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

public struct FlowLayout: Layout {
    public var spacing: CGFloat = 8
    public var lineSpacing: CGFloat = 8

    public init(spacing: CGFloat = 8, lineSpacing: CGFloat = 8) {
        self.spacing = spacing
        self.lineSpacing = lineSpacing
    }

    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > maxWidth, x > 0 {
                x = 0
                y += rowHeight + lineSpacing
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: maxWidth.isFinite ? maxWidth : x, height: y + rowHeight)
    }

    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX, x > bounds.minX {
                x = bounds.minX
                y += rowHeight + lineSpacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

public struct SectionHeaderView: View {
    public let title: String
    public var actionTitle: String?
    public var action: (() -> Void)?

    public init(_ title: String, actionTitle: String? = nil, action: (() -> Void)? = nil) {
        self.title = title
        self.actionTitle = actionTitle
        self.action = action
    }

    public var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.headline)
                .foregroundStyle(.primary)
            Spacer()
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(LexiconTheme.accent)
            }
        }
    }
}

public struct OfflineBadge: View {
    public var inToolbar: Bool = false

    public init(inToolbar: Bool = false) {
        self.inToolbar = inToolbar
    }

    public var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "internaldrive")
                .font(.caption2.weight(.semibold))
            Text("Offline")
                .font(.caption2.weight(.semibold))
        }
        .foregroundStyle(.secondary)
        .padding(.horizontal, inToolbar ? 4 : 8)
        .padding(.vertical, inToolbar ? 0 : 3)
        .background {
            if !inToolbar {
                Capsule().fill(Color(.tertiarySystemFill))
            }
        }
        .accessibilityLabel("Offline dictionary active")
    }
}
