// swift-tools-version: 6.0
import PackageDescription
import Foundation
let package = Package(
    name: "Miracle", platforms: [.macOS(.v13)],
    products: [.executable(name: "Miracle", targets: ["Miracle"])],
    targets: [
        .systemLibrary(name: "CArchive", path: "app-files/Core/CArchive"),
        .executableTarget(name: "Miracle", dependencies: ["CArchive"], path: ".", exclude: [".build", "app-files/.build", "app-files/Resources/Engines", "readme", "app-files/Resources/AppIcon.iconset", "app-files/Core/CArchive", "app-files/Miracle.xcodeproj", "app-files/Tests", "app-files/Resources/AppIcon.icns",  "app-files/Resources/Info.plist", "app-files/Resources/Licenses", "app-files/Resources/Miracle.entitlements", "app-files/Resources/Miracle-Bridging-Header.h", "app-files/Resources/OfficeEngine.entitlements", "app-files/Windows", "web-frontend", "LICENSE", "NOTICE.md", "vercel.json", "app-files/Scripts", "app-files/Docs", "README.md", "CHANGELOG.md", "output", "app-files/output"].filter { FileManager.default.fileExists(atPath:URL(fileURLWithPath:#filePath).deletingLastPathComponent().appendingPathComponent($0).path) }, sources: ["app-files/App", "app-files/Core", "backend/Engines", "backend/Services", "app-files/Features", "backend/Persistence", "app-files/Shared"], resources: [.copy("app-files/Resources/Fonts"),.copy("app-files/Resources/BrandLogo.png"),.copy("app-files/Resources/TeX"),.copy("app-files/Resources/OptionProfiles.json"),.copy("app-files/Resources/ToolCatalog.json"),.copy("app-files/Resources/ContextActions.json")], linkerSettings: [.linkedLibrary("sqlite3"), .linkedLibrary("archive")]),
        .testTarget(name: "MiracleTests", dependencies: ["Miracle"], path: "app-files/Tests/Unit")
    ], swiftLanguageModes: [.v6]
)
