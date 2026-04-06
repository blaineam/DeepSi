//
//  AudioRecorder.swift
//  Deepsi
//
//  Created by blaine on 5/22/23.
//

import AVFoundation

class AudioRecorder: NSObject, AVAudioRecorderDelegate {
    var recordingSession: AVAudioSession!
    var audioRecorder: AVAudioRecorder!

    public var audioFilename: URL!
    
    var fileNamer: FileNamer = FileNamer()
    
    public var completion: (URL?) -> () = {_ in }
    
    public func start() {
        recordingSession = AVAudioSession.sharedInstance()

        do {
            try recordingSession.setCategory(.playAndRecord, mode: .default)
            try recordingSession.setActive(true)
            AVAudioApplication.requestRecordPermission { [unowned self] allowed in
                DispatchQueue.main.async {
                    if allowed {
                        self.record()
                    } else {
                    }
                }
            }
        } catch {
        }
    }
    
    public func stop(completion: @escaping (URL?) -> Void) {
        self.completion = completion
        if audioRecorder != nil {
            audioRecorder.stop()
            audioRecorder = nil
        } else {
            self.completion(nil)
        }
    }
    
    private func record() {
        self.audioFilename = fileNamer.new(name: "Audio", ext: "m4a")
        let settings = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: 44100.0,
            AVNumberOfChannelsKey: 2,
            AVEncoderBitRateKey: 128000
        ] as [String : Any]

        do {
            audioRecorder = try AVAudioRecorder(url: self.audioFilename, settings: settings)
            audioRecorder.delegate = self
            audioRecorder.record()
        } catch {
            audioRecorder = nil
        }
        #if DEBUG
        print("mic is capturing audio")
        #endif
    }
    
    func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        if flag {
            #if DEBUG
            print("mic audio was saved")
            #endif
            self.completion(self.audioFilename);
        } else {
            self.completion(nil)
        }
    }
    
    func audioRecorderEncodeErrorDidOccur(_ recorder: AVAudioRecorder, error: Error?) {
        #if DEBUG
        print("audioRecorderEncodeErrorDidOccur")
        #endif
    }
    
    func getDocumentsDirectory() -> URL {
        let paths = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)
        return paths[0]
    }
}
