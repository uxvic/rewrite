import SwiftUI
import Combine

/// Dictation as one floating glass card, built to the Hoy reference
/// (design/reference/hoy/01 and 03): language + a rolling live waveform on top,
/// the transcript in the middle, then status and controls. It hangs under the
/// menu-bar icon (or hugs the bottom when pinned there) and springs in.
struct VoiceOverlayView: View {
    @ObservedObject var speech: SpeechManager
    @ObservedObject private var layout = SurfaceLayout.shared
    var onDone: () -> Void
    var onCancel: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false
    @State private var pulse = false
    @State private var startedAt = Date()
    @State private var levels: [CGFloat] = Array(repeating: 0, count: Self.barCount)
    @State private var textHeight: CGFloat = 0

    private static let barCount = 44
    /// Beyond this the transcript keeps showing the newest words and fades the
    /// oldest ones out at the top, instead of scrolling (which clipped them).
    private static let transcriptCap: CGFloat = 132
    private let sampler = Timer.publish(every: 0.07, on: .main, in: .common).autoconnect()

    var body: some View {
        card
            .scaleEffect(appeared ? 1 : 0.96, anchor: layout.bottomAnchored ? .bottom : .top)
            .opacity(appeared ? 1 : 0)
            .offset(y: appeared ? 0 : (layout.bottomAnchored ? 10 : -10))
            .padding(.horizontal, 22)
            // Matches the side gutters so the bloom and shadow never clip; follows
            // the pinned-to-bottom anchoring like the main surface.
            .padding(layout.bottomAnchored ? .bottom : .top, 22)
            .frame(width: 424, height: 700, alignment: layout.bottomAnchored ? .bottom : .top)
            .onAppear {
                startedAt = Date()
                withAnimation(reduceMotion ? .easeOut(duration: 0.15)
                                           : .spring(response: 0.42, dampingFraction: 0.82)) { appeared = true }
                if !reduceMotion {
                    withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { pulse = true }
                }
            }
            .onReceive(sampler) { _ in
                guard speech.isRecording else { return }
                levels.removeFirst()
                levels.append(CGFloat(min(max(speech.level, 0), 1)))
            }
    }

    // MARK: Card

    private var card: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                HStack(spacing: 6) {
                    Image(systemName: "quote.bubble").font(.system(size: 14, weight: .regular))
                    Text("En").font(.system(size: 14, weight: .semibold))
                }
                .foregroundStyle(Theme.textPrimary.opacity(0.92))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Dictating in English")
                waveform
            }

            transcript

            HStack(spacing: 10) {
                recordingStatus
                Spacer(minLength: 8)
                Button(action: onCancel) {
                    HStack(spacing: 6) {
                        Image(systemName: "trash").font(.system(size: 13, weight: .regular))
                        Text("Esc").font(.system(size: 13, weight: .medium))
                    }
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.horizontal, 8).frame(height: 34)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.cancelAction)
                .help("Discard dictation")

                Button(action: onDone) {
                    HStack(spacing: 8) {
                        Text("Stop").font(.system(size: 14, weight: .semibold))
                        Image(systemName: "return").font(.system(size: 12, weight: .medium)).opacity(0.75)
                    }
                    .foregroundStyle(Theme.textPrimary)
                    .padding(.horizontal, 16).frame(height: 34)
                    .background(Capsule().fill(Color.white.opacity(0.16)))
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.defaultAction)
                .help("Stop and use this text")
            }
        }
        .padding(.horizontal, 20).padding(.top, 18).padding(.bottom, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .liquidGlass(RoundedRectangle(cornerRadius: 30, style: .continuous))
        // Thick-glass shading along the leading edge, as in the reference.
        .overlay(
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .fill(LinearGradient(stops: [
                    .init(color: Color.black.opacity(0.32), location: 0),
                    .init(color: .clear, location: 0.08),
                ], startPoint: .leading, endPoint: .trailing))
                .allowsHitTesting(false)
        )
        // A restrained bloom behind the glass: the "recording" light. It breathes
        // slowly (static under Reduce Motion) and stays inside the 22pt gutters.
        .background {
            RadialGradient(colors: [Theme.accent.opacity(0.30), Theme.accent.opacity(0)],
                           center: .center, startRadius: 8, endRadius: 190)
                .blur(radius: 24)
                .scaleEffect(pulse ? 1.0 : 0.94)
                .padding(-18)
                .allowsHitTesting(false)
        }
    }

    // MARK: Transcript

    /// Sizes to the words. Past the cap it stays bottom-aligned on the newest
    /// words and fades the oldest out at the top — no scroll view, so nothing is
    /// cut off mid-line.
    private var transcript: some View {
        let overflowing = textHeight > Self.transcriptCap
        return transcriptText
            .font(.system(size: 19, weight: .regular))
            .lineSpacing(3)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(GeometryReader { g in
                Color.clear.preference(key: VoiceTextHeightKey.self, value: g.size.height)
            })
            .frame(height: min(max(textHeight, 26), Self.transcriptCap), alignment: .bottom)
            .clipped()
            .mask {
                LinearGradient(stops: [
                    .init(color: overflowing ? .clear : .black, location: 0),
                    .init(color: .black, location: overflowing ? 0.28 : 0),
                    .init(color: .black, location: 1),
                ], startPoint: .top, endPoint: .bottom)
            }
            .onPreferenceChange(VoiceTextHeightKey.self) { textHeight = $0 }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: textHeight)
            .accessibilityLabel(speech.transcript.isEmpty ? "Listening" : speech.transcript)
    }

    /// Transcript with a slim live caret while recording.
    private var transcriptText: Text {
        let base = Text(displayText).foregroundColor(transcriptColor)
        if speech.isRecording && speech.errorMessage == nil && !speech.transcript.isEmpty {
            return base + Text(" ▏").foregroundColor(Theme.accent.opacity(0.85))
        }
        return base
    }

    private var displayText: String {
        if let err = speech.errorMessage { return err }
        return speech.transcript.isEmpty ? "Listening…" : speech.transcript
    }

    private var transcriptColor: Color {
        if speech.errorMessage != nil { return Theme.ledFail }
        return speech.transcript.isEmpty ? Theme.textSecondary : Theme.textPrimary
    }

    // MARK: Status

    private var recordingStatus: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let secs = max(0, Int(ctx.date.timeIntervalSince(startedAt)))
            HStack(spacing: 8) {
                Circle()
                    .fill(Color(red: 1, green: 0.42, blue: 0.48))
                    .frame(width: 9, height: 9)
                    .opacity(speech.isRecording ? (pulse ? 1 : 0.45) : 0.3)
                Text(speech.errorMessage != nil ? "Couldn't listen" : "Recording")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Theme.textPrimary.opacity(0.9))
                Text(String(format: "%d:%02d", secs / 60, secs % 60))
                    .font(.system(size: 14, weight: .regular).monospacedDigit())
                    .foregroundStyle(Theme.textSecondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Waveform

    /// A rolling history of the mic level, newest on the right: dots in silence,
    /// bars while speaking — like the reference.
    private var waveform: some View {
        HStack(alignment: .center, spacing: 3) {
            ForEach(levels.indices, id: \.self) { i in
                let v = levels[i]
                Capsule()
                    .fill(Color.white.opacity(0.38 + Double(v) * 0.62))
                    .frame(width: 2.5, height: 2.5 + v * 22)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: 26, alignment: .trailing)
        .clipped()
        .animation(reduceMotion ? nil : .linear(duration: 0.07), value: levels)
        .accessibilityHidden(true)
    }
}

private struct VoiceTextHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}
