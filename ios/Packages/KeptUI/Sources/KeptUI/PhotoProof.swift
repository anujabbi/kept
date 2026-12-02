// Port of core/ui/PhotoProof.kt.

import Foundation
import SwiftUI
#if canImport(UIKit)
import AVFoundation
import UIKit
#endif

/// A new file for a photo proof, `proof/proof_<milliseconds>.jpg` under `filesDir` (the app's
/// Application Support folder unless another is given). The `proof` folder is made if missing.
public func newProofFile(_ filesDir: URL = URL.applicationSupportDirectory) -> URL {
    newProofFile(in: filesDir.appendingPathComponent("proof", isDirectory: true))
}

/// A new file for a photo proof, `proof_<milliseconds>.jpg`, directly in `directory`, which is made
/// if missing. The app passes the data layer's proof folder, in the container it shares with its
/// extensions, so a stored file name is found again where the store looks for it.
public func newProofFile(in directory: URL) -> URL {
    try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    return directory.appendingPathComponent("proof_\(Int((Date().timeIntervalSince1970 * 1000).rounded(.down))).jpg")
}

/// The system camera, for one picture. `onDone` gets the JPEG it saved into `newProofFile()`, or
/// nil when the picture was cancelled or could not be saved, and at once when there is no camera
/// (the Simulator, a Mac). Show it full screen; `View.photoTick(isPresented:onSaved:)` does.
public struct PhotoProofCamera: View {
    private let directory: URL?
    private let onDone: (URL?) -> Void

    /// `directory` is the folder the picture is saved into; nil means `newProofFile()`'s default.
    public init(directory: URL? = nil, onDone: @escaping (URL?) -> Void) {
        self.directory = directory
        self.onDone = onDone
    }

    /// False where no camera exists: the Simulator and the Mac.
    public static var isAvailable: Bool {
        #if canImport(UIKit)
        UIImagePickerController.isSourceTypeAvailable(.camera)
        #else
        false
        #endif
    }

    public var body: some View {
        #if canImport(UIKit)
        if Self.isAvailable {
            CameraPicker(directory: directory, onDone: onDone).ignoresSafeArea().background(Color.black)
        } else {
            Color.black.onAppear { onDone(nil) }
        }
        #else
        Color.clear.onAppear { onDone(nil) }
        #endif
    }
}

extension View {
    /// Ticking a photo habit, shared by Home and the lock screen so a proof is saved the same way
    /// from both. When `isPresented` turns true: ask for the camera permission, take the picture
    /// into `newProofFile()`, and when the camera says the picture was taken, play the tick haptic
    /// and hand `onSaved` the file's path. `isPresented` goes back to false when the camera closes,
    /// and at once when the camera is refused or missing. The row's tap sets it to true.
    ///
    /// `directory` is where the picture is saved (nil: `newProofFile()`'s default).
    public func photoTick(isPresented: Binding<Bool>, directory: URL? = nil, onSaved: @escaping (_ path: String) -> Void) -> some View {
        modifier(PhotoTick(isPresented: isPresented, directory: directory, onSaved: onSaved))
    }
}

private struct PhotoTick: ViewModifier {
    @Binding var isPresented: Bool
    let directory: URL?
    let onSaved: (String) -> Void
    @State private var showsCamera = false

    func body(content: Content) -> some View {
        #if canImport(UIKit)
        content
            .onChange(of: isPresented) { _, wanted in
                if wanted, !showsCamera { Task { await open() } }
            }
            .fullScreenCover(isPresented: $showsCamera, onDismiss: { isPresented = false }) {
                PhotoProofCamera(directory: directory, onDone: finish)
            }
        #else
        content.onChange(of: isPresented) { _, wanted in
            if wanted { isPresented = false }
        }
        #endif
    }

    #if canImport(UIKit)
    private func open() async {
        guard PhotoProofCamera.isAvailable, await AVCaptureDevice.requestAccess(for: .video) else {
            isPresented = false
            return
        }
        showsCamera = true
    }

    private func finish(_ url: URL?) {
        showsCamera = false
        isPresented = false
        if let url {
            rememberHaptics().habitTicked()
            onSaved(url.path)
        }
    }
    #endif
}

#if canImport(UIKit)
private struct CameraPicker: UIViewControllerRepresentable {
    let directory: URL?
    let onDone: (URL?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(directory: directory, onDone: onDone) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ picker: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        private let directory: URL?
        private let onDone: (URL?) -> Void

        init(directory: URL?, onDone: @escaping (URL?) -> Void) {
            self.directory = directory
            self.onDone = onDone
        }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            guard let image = info[.originalImage] as? UIImage, let data = image.jpegData(compressionQuality: 0.9) else {
                onDone(nil)
                return
            }
            let file = directory.map(newProofFile(in:)) ?? newProofFile()
            do {
                try data.write(to: file, options: .atomic)
                onDone(file)
            } catch {
                onDone(nil)
            }
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            onDone(nil)
        }
    }
}
#endif
