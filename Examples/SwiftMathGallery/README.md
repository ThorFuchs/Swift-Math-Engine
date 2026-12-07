# SwiftMathGallery

A small iOS/iPadOS consumer of the public `SwiftMathEngine` and `SwiftMathUI` products. Open `SwiftMathGallery.xcodeproj`, select an iOS simulator, and run the `SwiftMathGallery` scheme. The segmented control switches layout profiles. The gallery compiles each example once and uses the retained expressions for native views and exports.

The app writes Presentation MathML and the selected profile's SVG, PNG, and PDF to its Documents directory. Switch profiles to generate both sets. Diagnostics and unsuccessful operations appear in the gallery. The example uses the local Swift package and its bundled fonts; it does not install system fonts.
