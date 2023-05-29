//
//  ContentView.swift
//  Deepsi
//
//  Created by blaine on 5/21/23.
//

import SwiftUI

struct ContentView: View {
    enum SwipeHVDirection: String {
        case left, right, up, down, none
    }

    func detectDirection(value: DragGesture.Value) -> SwipeHVDirection {
          if value.startLocation.x < value.location.x - 24 {
            return .left
          }
          if value.startLocation.x > value.location.x + 24 {
            return .right
          }
          if value.startLocation.y < value.location.y - 24 {
            return .down
          }
          if value.startLocation.y > value.location.y + 24 {
            return .up
          }
        return .none
    }
    
    @State private var recording: Bool = false
    @State private var cameraIcon: String = "record.circle"
    @ViewBuilder
    var body: some View {
        ZStack() {
            DepthView().edgesIgnoringSafeArea(.all).gesture(DragGesture()
                .onEnded { value in
                print("value ",value.translation.width)
                  let direction = self.detectDirection(value: value)
                    if direction == .left {
                        NotificationCenter.default.post(name: NSNotification.Name("DEEPSI.previousColor"), object: nil)
                    }
                    if direction == .right {
                        NotificationCenter.default.post(name: NSNotification.Name("DEEPSI.nextColor"), object: nil)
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
                                UIApplication.shared.open(URL(string:"photos-redirect://")!)
                            }) {
                                Image(systemName: "photo.circle").resizable().frame(width: 50, height: 50)
                            }
                            Spacer()
                            Button(action: {}) {
                                Image(systemName: self.cameraIcon).resizable().frame(width: 70, height: 70)
                            }
                            .simultaneousGesture(TapGesture().onEnded({ _ in
                                if recording {
                                    self.recording = false
                                    self.cameraIcon = "record.circle"
                                    NotificationCenter.default.post(name: NSNotification.Name("DEEPSI.stopRecording"), object: nil)
                                } else {
                                    NotificationCenter.default.post(name: NSNotification.Name("DEEPSI.capturePicture"), object: nil)
                                }
                            })).simultaneousGesture(LongPressGesture(minimumDuration: 0.1).onEnded({ _ in
                                self.recording = true
                                self.cameraIcon = "stop.circle"
                                NotificationCenter.default.post(name: NSNotification.Name("DEEPSI.startRecording"), object: nil)
                            }))
                            Spacer()
                            Button(action: {
                                  NotificationCenter.default.post(name: NSNotification.Name("DEEPSI.toggleCamera"), object: nil)
                            }) {
                                Image(systemName: "arrow.triangle.2.circlepath.camera").resizable().frame(width: 50, height: 40)
                            }
                            Spacer()
                        }
                    }
                } else {
                    HStack {
                        if UIApplication.shared.mainWindow?.windowScene?.interfaceOrientation  == UIInterfaceOrientation.landscapeRight {
                            Spacer()
                            
                            VStack {
                                Spacer()
                                Button(action: {
                                      NotificationCenter.default.post(name: NSNotification.Name("DEEPSI.toggleCamera"), object: nil)
                                }) {
                                    Image(systemName: "arrow.triangle.2.circlepath.camera").resizable().frame(width: 50, height: 40)
                                }
                                Spacer()
                                self.ShutterButton
                                Spacer()
                                Button(action: {
                                    UIApplication.shared.open(URL(string:"photos-redirect://")!)
                                }) {
                                    Image(systemName: "photo.circle").resizable().frame(width: 50, height: 50)
                                }
                                Spacer()
                            }
                        }
                        if UIApplication.shared.mainWindow?.windowScene?.interfaceOrientation  == UIInterfaceOrientation.landscapeLeft {
                            VStack {
                                Spacer()
                                Button(action: {
                                    UIApplication.shared.open(URL(string:"photos-redirect://")!)
                                }) {
                                    Image(systemName: "photo.circle").resizable().frame(width: 50, height: 50)
                                }
                                Spacer()
                                self.ShutterButton
                                Spacer()
                                Button(action: {
                                      NotificationCenter.default.post(name: NSNotification.Name("DEEPSI.toggleCamera"), object: nil)
                                }) {
                                    Image(systemName: "arrow.triangle.2.circlepath.camera").resizable().frame(width: 50, height: 40)
                                }
                                Spacer()
                            }
                            Spacer()
                        }
                    }
                }
            }
        }.tint(.accentColor)
    }
    var ShutterButton: some View {
        return Button(action: {}) {
                Image(systemName: self.cameraIcon).resizable().frame(width: 70, height: 70)
            }
            .simultaneousGesture(TapGesture().onEnded({ _ in
                if recording {
                    self.recording = false
                    self.cameraIcon = "record.circle"
                    NotificationCenter.default.post(name: NSNotification.Name("DEEPSI.stopRecording"), object: nil)
                } else {
                    NotificationCenter.default.post(name: NSNotification.Name("DEEPSI.capturePicture"), object: nil)
                }
            })).simultaneousGesture(LongPressGesture(minimumDuration: 0.1).onEnded({ _ in
                self.recording = true
                self.cameraIcon = "stop.circle"
                NotificationCenter.default.post(name: NSNotification.Name("DEEPSI.startRecording"), object: nil)
            }))
    }
}

struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView()
    }
}
