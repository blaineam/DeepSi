//
//  ContentView.swift
//  Deepsi
//
//  Created by blaine on 5/21/23.
//

import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass
import MillerKit

struct ContentView: View {
    enum SwipeHVDirection: String {
        case left, right, up, down, none 
    }

    func detectDirection(value: DragGesture.Value) -> SwipeHVDirection {
        Self.direction(from: value.startLocation, to: value.location)
    }

    /// Pure gesture classification (24 pt threshold, horizontal first).
    /// NB: the case names are historical — a finger moving RIGHT yields
    /// `.left` (→ previous color) and moving LEFT yields `.right` (→ next).
    static func direction(from start: CGPoint, to end: CGPoint) -> SwipeHVDirection {
          if start.x < end.x - 24 {
            return .left
          }
          if start.x > end.x + 24 {
            return .right
          }
          if start.y < end.y - 24 {
            return .down
          }
          if start.y > end.y + 24 {
            return .up
          }
        return .none
    }

    /// The color-cycling notification a classified swipe posts, if any.
    static func colorNotification(for direction: SwipeHVDirection) -> Notification.Name? {
        switch direction {
        case .left: return Notification.Name("DEEPSI.previousColor")
        case .right: return Notification.Name("DEEPSI.nextColor")
        default: return nil
        }
    }
    
    @State private var recording: Bool = false
    // Screenshot mode's gallery scene opens the gallery sheet at launch.
    @State private var showGallery: Bool = ScreenshotMode.scene?.opensGallery == true
    @State private var showAbout: Bool = false
    /// The looks picker. Screenshot mode's looks scene opens it at launch.
    @State private var showLooks: Bool = ScreenshotMode.scene == .looks || ScreenshotMode.scene == .mixer
    /// The store, opened on what was just tapped.
    @State private var offer: StoreOffer? = ScreenshotMode.scene?.storeOffer

    /// Where the landscape control column (shutter, gallery, camera flip) goes. On a phone it follows the
    /// device like the stock Camera's controls do: trailing in `landscapeRight`, leading in `landscapeLeft`.
    /// On a tablet-sized canvas — the unfolded iPhone Duo's inner display (~669 pt tall), an iPad — the stock
    /// Camera keeps the shutter on the RIGHT whichever way it is held, and so does Deepsi: the primary
    /// controls sit under the right thumb, below the Duo's status column, never on the far left.
    static func controlsOnTrailingEdge(orientation: UIInterfaceOrientation?, canvas: CGSize) -> Bool {
        if min(canvas.width, canvas.height) >= 600 { return true }
        return orientation == .landscapeRight
    }

    private var currentOrientation: UIInterfaceOrientation? {
        guard let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene else {
            return nil
        }
        return windowScene.effectiveGeometry.interfaceOrientation
    }

    @ViewBuilder
    var body: some View {
        ZStack() {
            DepthView().edgesIgnoringSafeArea(.all).gesture(DragGesture()
                .onEnded { value in
                #if DEBUG
                print("value ",value.translation.width)
                #endif
                  let direction = self.detectDirection(value: value)
                    if let name = Self.colorNotification(for: direction) {
                        NotificationCenter.default.post(name: name, object: nil)
                    }
                }
            )
            GeometryReader { geometry in
                if geometry.size.height > geometry.size.width {
                    VStack {
                        Spacer()
                        HStack {
                            Spacer()
                            Button(action: {
                                showGallery = true
                            }) {
                                Image(systemName: "photo").resizable().padding(15)
                            }.frame(width: 50, height: 50).glassEffect(.regular, in: .circle)
                            .accessibilityIdentifier("GalleryButton")
                            Spacer()
                            shutterButton(stopIcon: "stop")
                            Spacer()
                            Button(action: {
                                  NotificationCenter.default.post(name: NSNotification.Name("DEEPSI.toggleCamera"), object: nil)
                            }) {
                                Image(systemName: "arrow.triangle.2.circlepath.camera").resizable().padding(15)
                            }.frame(width: 50, height: 50).glassEffect(.regular, in: .circle)
                            .accessibilityIdentifier("CameraToggleButton")
                            Spacer()
                        }
                    }
                } else {
                    HStack {
                        if Self.controlsOnTrailingEdge(orientation: currentOrientation, canvas: geometry.size) {
                            Spacer()
                            
                            VStack {
                                Spacer()
                                Button(action: {
                                      NotificationCenter.default.post(name: NSNotification.Name("DEEPSI.toggleCamera"), object: nil)
                                }) {
                                    Image(systemName: "arrow.triangle.2.circlepath.camera").resizable().padding(15)
                                }.frame(width: 50, height: 50).glassEffect(.regular, in: .circle)
                                .accessibilityIdentifier("CameraToggleButton")
                                Spacer()
                                shutterButton(stopIcon: "stop.circle")
                                Spacer()
                                Button(action: {
                                    showGallery = true
                                }) {
                                    Image(systemName: "photo").resizable().padding(15)
                                }.frame(width: 50, height: 50).glassEffect(.regular, in: .circle)
                                .accessibilityIdentifier("GalleryButton")
                                Spacer()
                            }
                        }
                        if currentOrientation == UIInterfaceOrientation.landscapeLeft,
                           !Self.controlsOnTrailingEdge(orientation: currentOrientation, canvas: geometry.size) {
                            VStack {
                                Spacer()
                                Button(action: {
                                    showGallery = true
                                }) {
                                    Image(systemName: "photo.circle").resizable().padding(15)
                                }.frame(width: 50, height: 50).glassEffect(.regular, in: .circle)
                                .accessibilityIdentifier("GalleryButton")
                                Spacer()
                                shutterButton(stopIcon: "stop.circle")
                                Spacer()
                                Button(action: {
                                      NotificationCenter.default.post(name: NSNotification.Name("DEEPSI.toggleCamera"), object: nil)
                                }) {
                                    Image(systemName: "arrow.triangle.2.circlepath.camera").resizable().padding(15)
                                }.frame(width: 50, height: 50).glassEffect(.regular, in: .circle)
                                .accessibilityIdentifier("CameraToggleButton")
                                Spacer()
                            }
                            Spacer()
                        }
                    }
                }
            }
            VStack {
                HStack {
                    Button(action: {
                        showLooks = true
                    }) {
                        Image(systemName: "swatchpalette").resizable().aspectRatio(contentMode: .fit).padding(11)
                    }.frame(width: 40, height: 40).glassEffect(.regular, in: .circle)
                    .accessibilityLabel(Text("Looks"))
                    .accessibilityIdentifier("LooksButton")
                    Spacer()
                    Button(action: {
                        showAbout = true
                    }) {
                        Image(systemName: "info").resizable().padding(12)
                    }.frame(width: 40, height: 40).glassEffect(.regular, in: .circle)
                    .accessibilityLabel(Text("About DeepSi"))
                    .accessibilityIdentifier("AboutButton")
                }
                Spacer()
            }.padding()
        }
        .tint(.accentColor)
        #if DEBUG
        .uiTestInstrumented()
        #endif
        .sheet(isPresented: $showGallery) {
            GalleryView(isPresented: $showGallery)
                .presentationSizing(.page)
        }
        .sheet(isPresented: $showAbout) {
            AboutView(isPresented: $showAbout)
        }
        .sheet(isPresented: $showLooks, onDismiss: { LookSession.shared.stopTrying() }) {
            LooksView(isPresented: $showLooks)
        }
        .sheet(item: $offer) { offer in
            ProSheet(first: offer.first, opensUltimate: offer.opensUltimate)
        }
        .onReceive(NotificationCenter.default.publisher(for: ProAccess.showSheetNotification)) { note in
            offer = StoreOffer(first: note.object as? Unlock ?? .pro)
        }
        .onChange(of: showGallery) { _, open in if !open, !recording { PlansOffer.center.calmMoment() } }
        .onChange(of: recording) { _, now in if now { PlansOffer.center.startedSomething() } }
        .suiteOffer(PlansOffer.center) { ProSheet() }
    }
    /// How long the shutter is held before it counts as a hold rather than a tap.
    static let holdToRecordSeconds = 0.3

    enum ShutterAction: Equatable { case takePhoto, startRecording, stopRecording }

    /// A tap takes a photo, a hold starts recording, and either one stops a recording that is running.
    static func shutterAction(held: Bool, recording: Bool) -> ShutterAction {
        if recording { return .stopRecording }
        return held ? .startRecording : .takePhoto
    }

    /// The one shutter, for every layout. A press is a hold OR a tap, never both, and which one it was is read
    /// from the finger's own touch times (see `ShutterPressRecognizer`), so it can't depend on the device or on
    /// how busy the app is.
    private func shutterButton(stopIcon: String) -> some View {
        Button(action: {}) {
            Image(systemName: recording ? stopIcon : "record.circle").resizable().padding(15)
        }.frame(width: 70, height: 70).glassEffect(.regular, in: .circle)
            .accessibilityIdentifier("ShutterButton")
            #if DEBUG
            .uiTestValue(recording ? "recording" : "idle")
            #endif
            .gesture(ShutterPressGesture { shutterPressed(held: $0) })
    }

    private func shutterPressed(held: Bool) {
        // A look that is only being tried is never captured: the press puts the person's own look back.
        guard recording || LookSession.shared.trying == nil else { return LookSession.shared.stopTrying() }
        switch Self.shutterAction(held: held, recording: recording) {
        case .takePhoto:
            NotificationCenter.default.post(name: NSNotification.Name("DEEPSI.capturePicture"), object: nil)
        case .startRecording:
            guard ProStore.shared.isPro else { offer = StoreOffer(first: .pro); return }
            recording = true
            NotificationCenter.default.post(name: NSNotification.Name("DEEPSI.startRecording"), object: nil)
        case .stopRecording:
            recording = false
            NotificationCenter.default.post(name: NSNotification.Name("DEEPSI.stopRecording"), object: nil)
        }
    }
}

/// The shutter press as a SwiftUI gesture: calls `onPress` once per press, `true` for a hold (while the finger is
/// still down) and `false` for a tap.
struct ShutterPressGesture: UIGestureRecognizerRepresentable {
    let onPress: (_ held: Bool) -> Void

    func makeUIGestureRecognizer(context: Context) -> ShutterPressRecognizer {
        let recognizer = ShutterPressRecognizer(target: nil, action: nil)
        recognizer.onPress = onPress
        return recognizer
    }

    func updateUIGestureRecognizer(_ recognizer: ShutterPressRecognizer, context: Context) {
        recognizer.onPress = onPress
    }

    // The recognizer reports through `onPress`.
    func handleUIGestureRecognizerAction(_ recognizer: ShutterPressRecognizer, context: Context) {}
}

/// Tells a tap from a hold by when the finger went down and came up, not by when the app got round to it.
///
/// A timer alone gets this wrong when the main thread is busy, as it is right after a photo: the finger is already
/// up, but the timer fires before the app has seen the release, and a quick tap starts a recording. So a hold
/// starts only after one more short wait that ends on time, which lets any pending release arrive first, and a
/// release is always judged by its touch times.
final class ShutterPressRecognizer: UIGestureRecognizer {
    /// The short wait before a hold starts, for a release that has not been delivered yet.
    static let settleSeconds = 0.02
    /// A wait that ends this late means the main thread was busy, so a release may still be pending.
    static let lateness = 0.05
    /// A press that slides further than this before it counts as a hold is neither a tap nor a hold.
    static let maximumSlide = 44.0

    var onPress: ((_ held: Bool) -> Void)?

    private weak var finger: UITouch?
    private var downAt: TimeInterval = 0
    private var downPoint: CGPoint = .zero
    private var settleDueAt: TimeInterval = 0

    override init(target: Any?, action: Selector?) {
        super.init(target: target, action: action)
        cancelsTouchesInView = false
        delaysTouchesEnded = false
    }

    nonisolated static func isHold(downAt: TimeInterval, upAt: TimeInterval) -> Bool {
        upAt - downAt >= ContentView.holdToRecordSeconds
    }

    nonisolated static func ranLate(dueAt: TimeInterval, now: TimeInterval) -> Bool {
        now - dueAt > lateness
    }

    // The shutter's Button only draws the press; neither recognizer may cancel the other.
    override func canPrevent(_ preventedGestureRecognizer: UIGestureRecognizer) -> Bool { false }
    override func canBePrevented(by preventingGestureRecognizer: UIGestureRecognizer) -> Bool { false }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        guard finger == nil, let touch = touches.first else {
            touches.forEach { ignore($0, for: event) }
            return
        }
        finger = touch
        downAt = touch.timestamp
        downPoint = touch.location(in: nil)
        perform(#selector(settle), with: nil, afterDelay: ContentView.holdToRecordSeconds, inModes: [.common])
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard state == .possible, let finger, touches.contains(finger) else { return }
        let point = finger.location(in: nil)
        if hypot(point.x - downPoint.x, point.y - downPoint.y) > Self.maximumSlide { state = .failed }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let finger, touches.contains(finger) else { return }
        if state == .possible {
            onPress?(Self.isHold(downAt: downAt, upAt: finger.timestamp))
        }
        state = .ended
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let finger, touches.contains(finger) else { return }
        state = state == .possible ? .failed : .cancelled
    }

    override func reset() {
        super.reset()
        NSObject.cancelPreviousPerformRequests(withTarget: self)
        finger = nil
    }

    /// Still down after the hold time, as far as the app knows: wait a moment for a release that is on its way.
    @objc private func settle() {
        settleDueAt = ProcessInfo.processInfo.systemUptime + Self.settleSeconds
        perform(#selector(startHold), with: nil, afterDelay: Self.settleSeconds, inModes: [.common])
    }

    @objc private func startHold() {
        guard finger != nil, state == .possible else { return }
        if Self.ranLate(dueAt: settleDueAt, now: ProcessInfo.processInfo.systemUptime) { return settle() }
        state = .began
        onPress?(true)
    }
}

/// About/Support sheet: the app's only settings-adjacent surface, so the
/// MillerKit support + rating sections live here.
struct AboutView: View {
    @Binding var isPresented: Bool
    @State private var showPro = false

    var body: some View {
        NavigationView {
            Form {
                Section {
                    // The store any time, not only behind something locked.
                    Button { showPro = true } label: { Label("Pro and Look Packs", systemImage: "sparkles") }
                        .accessibilityIdentifier("AboutPro")
                }
                SupportSection(app: .deepSi)
                LoveThisAppSection(app: .deepSi)
                // A sheet titled "About DeepSi" that never showed a version or
                // a privacy policy. AboutSection supplies both.
                AboutSection(app: .deepSi)
            }
            .accessibilityIdentifier("AboutForm")
            .navigationTitle(Text("About DeepSi"))
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarItems(trailing: Button(action: {
                isPresented = false
            }) {
                Text("Done")
            }
            .accessibilityIdentifier("AboutDoneButton"))
        }
        .sheet(isPresented: $showPro) { ProSheet() }
        #if DEBUG
        .uiTestInstrumented()
        #endif
    }
}

struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView()
    }
}
