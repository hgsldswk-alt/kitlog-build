import SwiftUI
import UIKit
import AVFoundation

struct CameraPage: View {
    let guide: Data?
    let finish: (Data?) -> Void
    @State private var ready = false
    @State private var problem = ""

    var body: some View {
        Group {
            if ready {
                Capture(guide: guide, finish: finish) { reason in
                    problem = reason
                    ready = false
                }.ignoresSafeArea()
            } else if !problem.isEmpty {
                VStack(spacing: 20) {
                    Image(systemName: "camera").font(.largeTitle)
                    Text(problem).multilineTextAlignment(.center)
                    Button("返回") { finish(nil) }.buttonStyle(ActionStyle())
                }.padding(24)
            } else { ProgressView() }
        }
        .task {
            guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
                problem = s("此设备没有可用相机，请改用选图即记。")
                return
            }
            if await AVCaptureDevice.requestAccess(for: .video) {
                ready = true
            } else {
                problem = s("未获相机权限，可改用选图即记。")
            }
        }
    }
}

private struct Capture: UIViewControllerRepresentable {
    let guide: Data?
    let finish: (Data?) -> Void
    let fail: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let camera = UIImagePickerController()
        camera.sourceType = .camera
        camera.cameraCaptureMode = .photo
        camera.delegate = context.coordinator
        camera.showsCameraControls = true
        if let guideImage = Photo.image(guide) {
            let overlay = UIImageView(image: guideImage)
            overlay.frame = camera.view.bounds
            overlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            overlay.contentMode = .scaleAspectFit
            overlay.alpha = 0.28
            overlay.isUserInteractionEnabled = false
            camera.cameraOverlayView = overlay
        }
        return camera
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: Capture
        init(parent: Capture) { self.parent = parent }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.finish(nil) }
        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            guard let original = info[.originalImage] as? UIImage,
                  let raw = original.jpegData(compressionQuality: 0.94),
                  let data = Photo.pack(raw) else {
                parent.fail(s("无法读取照片，请改选本机图片。"))
                return
            }
            parent.finish(data)
        }
    }
}
