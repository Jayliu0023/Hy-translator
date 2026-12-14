// swift-tools-version: 5.9
import PackageDescription
import AppleProductTypes

let package = Package(
    name: "Hy-translator",
    platforms: [.iOS("18.0")],
    products: [
        .iOSApplication(
            name: "Hy-translator",
            targets: ["AppModule"],
            bundleIdentifier: "com.jayliu.hytranslator.reader",
            displayVersion: "1.0",
            bundleVersion: "1",
            appIcon: .placeholder(icon: .book),
            accentColor: .presetColor(.green),
            supportedDeviceFamilies: [.pad],
            supportedInterfaceOrientations: [.portrait, .landscapeRight, .landscapeLeft, .portraitUpsideDown(.when(deviceFamilies: [.pad]))]
        )
    ],
    targets: [.executableTarget(name: "AppModule", path: ".")]
)
