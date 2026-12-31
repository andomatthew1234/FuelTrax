import AVFoundation
import PhotosUI
import SwiftUI
import FuelIntegrations

struct VehiclePhotoEditor: View {
    @Binding var photoID: String?
    let onCreate: (String) -> Void
    @State private var libraryItem: PhotosPickerItem?
    @State private var cameraOpen = false
    @State private var cameraData: Data?
    @State private var source: PhotoSource?
    @State private var error: String?
    @State private var accepting = false

    var body: some View {
        inputPicker
        if UIImagePickerController.isSourceTypeAvailable(.camera) {
            Button("Take a photo", systemImage: "camera") {
                Task {
                    if await AVCaptureDevice.requestAccess(for: .video) { cameraOpen = true }
                    else { error = "Allow camera access in Settings, or choose a photo from your library." }
                }
            }
        }
        if photoID != nil {
            Button("Remove photo", role: .destructive) { photoID = nil }
                .accessibilityIdentifier("vehiclePhotoRemove")
        }
        if accepting { ProgressView("Opening photo") }
        if let error { Text(error).font(.footnote).foregroundStyle(.secondary) }
    }

    private var inputPicker: some View {
        PhotosPicker(selection: $libraryItem, matching: .images, preferredItemEncoding: .compatible) {
            Label(photoID == nil ? "Choose a photo" : "Replace photo", systemImage: "photo.on.rectangle")
        }
        .accessibilityIdentifier("vehiclePhotoLibrary")
        .disabled(accepting)
        .task(id: libraryItem) {
            guard let item = libraryItem else { return }
            accepting = true
            defer { accepting = false }
            do {
                guard let data = try await item.loadTransferable(type: Data.self) else { throw VehiclePhotoError.unreadable }
                try await prepare(data)
            } catch {
                if !Task.isCancelled { self.error = VehiclePhotoError.unreadable.localizedDescription }
            }
            if !Task.isCancelled { libraryItem = nil }
        }
        .fullScreenCover(isPresented: $cameraOpen, onDismiss: {
            if let data = cameraData {
                cameraData = nil
                Task {
                    do { try await prepare(data) }
                    catch { self.error = error.localizedDescription }
                }
            }
        }) {
            VehicleCamera { data in cameraData = data; cameraOpen = false }.ignoresSafeArea()
        }
        .sheet(item: $source) { input in
            VehicleCropEditor(image: input.image) { id in
                onCreate(id)
                photoID = id
            }
        }
    }

    private func prepare(_ data: Data) async throws {
        let image = try await Task.detached(priority: .userInitiated) { try VehiclePhotoProcessing.decode(data) }.value
        try Task.checkCancellation()
        error = nil
        source = PhotoSource(image: image)
    }

    private struct PhotoSource: Identifiable {
        let id = UUID()
        let image: CGImage
    }
}

private struct VehicleCamera: UIViewControllerRepresentable {
    let finish: (Data?) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(finish) }
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }
    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}
    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let finish: (Data?) -> Void
        init(_ finish: @escaping (Data?) -> Void) { self.finish = finish }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { finish(nil) }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            finish((info[.originalImage] as? UIImage)?.jpegData(compressionQuality: 0.91))
        }
    }
}

private struct VehicleCropEditor: View {
    @Environment(\.dismiss) private var dismiss
    let image: CGImage
    let save: (String) -> Void
    @State private var crop = VehiclePhotoCrop()
    @State private var gestureOrigin: VehiclePhotoCrop?
    @State private var masked: CGImage?
    @State private var useMask = false
    @State private var busy = false
    @State private var note: String?

    private var shown: CGImage { useMask ? masked ?? image : image }
    private var dimensions: CGSize { CGSize(width: image.width, height: image.height) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    GeometryReader { box in
                        let rect = crop.rect(in: dimensions)
                        let scale = box.size.width / rect.width
                        Image(decorative: shown, scale: 1)
                            .resizable()
                            .frame(width: dimensions.width * scale, height: dimensions.height * scale)
                            .offset(x: -rect.minX * scale, y: -rect.minY * scale)
                            .frame(width: box.size.width, height: box.size.height, alignment: .topLeading)
                            .background(Color(.secondarySystemBackground))
                            .clipped()
                            .contentShape(Rectangle())
                            .gesture(DragGesture().onChanged { value in
                                let original = gestureOrigin ?? crop
                                gestureOrigin = original
                                crop.center = CGPoint(x: original.center.x - value.translation.width / (dimensions.width * scale),
                                                      y: original.center.y - value.translation.height / (dimensions.height * scale))
                                crop.clamp(in: dimensions)
                            }.onEnded { _ in gestureOrigin = nil })
                            .simultaneousGesture(MagnifyGesture().onChanged { value in
                                let original = gestureOrigin ?? crop
                                gestureOrigin = original
                                crop.zoom = min(4, max(1, original.zoom * value.magnification))
                                crop.clamp(in: dimensions)
                            }.onEnded { _ in gestureOrigin = nil })
                    }
                    .aspectRatio(VehiclePhotoCrop.aspect, contentMode: .fit)
                    .clipShape(.rect(cornerRadius: 14))
                    .accessibilityElement().accessibilityLabel("Photo crop")
                    .accessibilityAction(named: "Move left") { move(-0.08, 0) }
                    .accessibilityAction(named: "Move right") { move(0.08, 0) }
                    .accessibilityAction(named: "Move up") { move(0, -0.08) }
                    .accessibilityAction(named: "Move down") { move(0, 0.08) }
                    Text("Drag to position your car. Pinch or use the slider to zoom.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Slider(value: $crop.zoom, in: 1...4) { Text("Zoom") }
                        .accessibilityIdentifier("vehiclePhotoZoom")
                        .onChange(of: crop.zoom) { crop.clamp(in: dimensions) }
                    Button(useMask ? "Restore background" : "Remove background", systemImage: "person.and.background.dotted") {
                        Task { await changeBackground() }
                    }.accessibilityIdentifier("vehicleRemoveBackground")
                    if busy { ProgressView("Processing photo") }
                    if let note { Text(note).font(.callout).foregroundStyle(.secondary) }
                }
                .padding().frame(maxWidth: 640).frame(maxWidth: .infinity)
            }
            .navigationTitle("Crop photo").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Use Photo") { Task { await commit() } }.accessibilityIdentifier("vehiclePhotoUse") }
            }
            .disabled(busy)
            .interactiveDismissDisabled(busy)
        }
    }

    private func move(_ x: CGFloat, _ y: CGFloat) {
        crop.center.x += x; crop.center.y += y
        crop.clamp(in: dimensions)
    }

    private func changeBackground() async {
        guard !busy else { return }
        note = nil
        if useMask || masked != nil { useMask.toggle(); return }
        busy = true
        defer { busy = false }
        do {
            let original = image
            masked = try await Task.detached(priority: .userInitiated) { try VehiclePhotoProcessing.foreground(original) }.value
            useMask = true
        } catch { note = "The background couldn’t be removed. Your cropped photo is ready to use." }
    }

    private func commit() async {
        guard !busy else { return }
        let source = shown, selection = crop
        busy = true
        defer { busy = false }
        do {
            let id = try await Task.detached(priority: .userInitiated) { try VehiclePhotoProcessing.save(source, crop: selection) }.value
            save(id); dismiss()
        } catch { note = error.localizedDescription }
    }
}
