// swift-tools-version: 6.0
import PackageDescription
import AppleProductTypes

let package = Package(
    name: "HyTranslator",
    platforms: [.iOS("18.0")],
    products: [
        .iOSApplication(
            name: "HyTranslator",
            targets: ["AppModule"],
            bundleIdentifier: "com.jayliu.hytranslator.reader",
            displayVersion: "1.0.1",
            bundleVersion: "2",
            appIcon: .placeholder(icon: .star),
            accentColor: .presetColor(.mint),
            supportedDeviceFamilies: [.pad],
            supportedInterfaceOrientations: [.portrait, .landscapeRight, .landscapeLeft, .portraitUpsideDown(.when(deviceFamilies: [.pad]))]
        )
    ],
    targets: [.executableTarget(name: "AppModule", path: ".")],
    swiftLanguageModes: [.v5]
)
