import XCTest
import ImageIO
import UniformTypeIdentifiers
import VideoToolbox
@testable import Miracle

final class HEICProbeTests: XCTestCase {
    func testMatrixHEICFixture() async throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("miracle-heic-" + UUID().uuidString)
        try fm.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: root) }
        let svg = root.appendingPathComponent("input.svg")
        let png = root.appendingPathComponent("input.png")
        try #"<svg xmlns="http://www.w3.org/2000/svg" width="80" height="40"><rect width="80" height="40" fill="red"/></svg>"#
            .write(to: svg, atomically: false, encoding: .utf8)
        try ImageEngine.write(ImageEngine.load(svg), to: png, format: "png", quality: 1)
        let image = try ImageEngine.load(png)
        let jpeg = try await ConversionEngine.run(input: png, category: .image, format: "jpg", directory: root)
        XCTAssertEqual(try ImageEngine.load(XCTUnwrap(jpeg.first)).width, 80)
        print("HEIC probe: SVG → PNG → JPEG reopened, \(image.width)x\(image.height)")
        do {
            let files = try await ConversionEngine.run(input: png, category: .image, format: "heic", directory: root)
            let decoded = try ImageEngine.load(XCTUnwrap(files.first))
            XCTAssertEqual(decoded.width, 80)
            XCTAssertEqual(decoded.height, 40)
            print("HEIC probe: matrix fixture reopened")
        } catch {
            print("HEIC probe: \(error.localizedDescription)")
            // Neither control writes to disk. Second input has no SVG, PNG or alpha.
            let rgb = try XCTUnwrap(CGContext(data: nil, width: 512, height: 512, bitsPerComponent: 8,
                bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
            rgb.fill(CGRect(x: 0, y: 0, width: 512, height: 512))
            var unavailable = 0
            for input in [image, try XCTUnwrap(rgb.makeImage())] {
                let data = NSMutableData()
                let dest = try XCTUnwrap(CGImageDestinationCreateWithData(data, UTType.heic.identifier as CFString, 1, nil))
                CGImageDestinationAddImage(dest, input, nil)
                let finalized = CGImageDestinationFinalize(dest)
                var session: VTCompressionSession?
                let status = VTCompressionSessionCreate(allocator: nil, width: Int32(input.width), height: Int32(input.height),
                    codecType: kCMVideoCodecType_HEVC, encoderSpecification: nil, imageBufferAttributes: nil,
                    compressedDataAllocator: nil, outputCallback: nil, refcon: nil, compressionSessionOut: &session)
                print("HEIC probe: \(input.width)x\(input.height) memory finalize=\(finalized) bytes=\(data.length) HEVC create=\(status)")
                if !finalized && data.length == 0 && (status == kVTInvalidSessionErr || status == kVTCouldNotFindVideoEncoderErr) { unavailable += 1 }
                if let session {
                    print("HEIC probe: HEVC prepare=\(VTCompressionSessionPrepareToEncodeFrames(session))")
                    VTCompressionSessionInvalidate(session)
                }
            }
            if unavailable == 2 {
                XCTAssertFalse(CapabilityRegistry.options(for: [png], mode: .convert).contains { $0.title == "HEIC" })
                throw XCTSkip("MIRACLE_INFRASTRUCTURE: both ImageIO memory controls failed and HEVC sessions are invalid")
            }
            throw error
        }
    }
}
