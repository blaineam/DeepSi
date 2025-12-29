//
//  UIImageExtensionTests.swift
//  DeepsiTests
//
//  Tests for UIImage extension methods
//

import XCTest
@testable import Deepsi

final class UIImageExtensionTests: XCTestCase {

    // MARK: - withColor Tests

    func testWithColorReturnsNonNilImage() {
        let size = CGSize(width: 100, height: 100)
        let originalImage = createTestImage(size: size)

        let tintedImage = originalImage.withColor(.red)

        XCTAssertNotNil(tintedImage, "withColor should return a non-nil image")
    }

    func testWithColorPreservesSize() {
        let size = CGSize(width: 100, height: 100)
        let originalImage = createTestImage(size: size)

        let tintedImage = originalImage.withColor(.blue)

        XCTAssertNotNil(tintedImage)
        XCTAssertEqual(tintedImage!.size.width, size.width, accuracy: 0.1)
        XCTAssertEqual(tintedImage!.size.height, size.height, accuracy: 0.1)
    }

    func testWithColorDifferentColors() {
        let image = createTestImage(size: CGSize(width: 50, height: 50))

        let redTinted = image.withColor(.red)
        let blueTinted = image.withColor(.blue)
        let greenTinted = image.withColor(.green)

        XCTAssertNotNil(redTinted)
        XCTAssertNotNil(blueTinted)
        XCTAssertNotNil(greenTinted)
    }

    func testWithColorPreservesScale() {
        let size = CGSize(width: 100, height: 100)
        let originalImage = createTestImage(size: size)

        let tintedImage = originalImage.withColor(.purple)

        XCTAssertNotNil(tintedImage)
        XCTAssertEqual(tintedImage!.scale, originalImage.scale)
    }

    // MARK: - Gradient Initializer Tests

    func testGradientInitializerWithValidColors() {
        let size = CGSize(width: 100, height: 50)
        let colors: [CGColor?] = [UIColor.red.cgColor, UIColor.blue.cgColor]

        let gradientImage = UIImage(size: size, colorsArr: colors)

        XCTAssertNotNil(gradientImage, "Gradient image should be created with valid colors")
    }

    func testGradientInitializerPreservesSize() {
        let size = CGSize(width: 200, height: 100)
        let colors: [CGColor?] = [UIColor.green.cgColor, UIColor.yellow.cgColor]

        let gradientImage = UIImage(size: size, colorsArr: colors)

        XCTAssertNotNil(gradientImage)
        // The gradient initializer creates a CGImage-backed UIImage
        // Size may be scaled by screen scale factor, so check proportions
        let aspectRatio = size.width / size.height
        let imageAspectRatio = gradientImage!.size.width / gradientImage!.size.height
        XCTAssertEqual(imageAspectRatio, aspectRatio, accuracy: 0.01, "Aspect ratio should be preserved")
    }

    func testGradientInitializerWithMultipleColors() {
        let size = CGSize(width: 100, height: 100)
        let colors: [CGColor?] = [
            UIColor.red.cgColor,
            UIColor.orange.cgColor,
            UIColor.yellow.cgColor,
            UIColor.green.cgColor
        ]

        let gradientImage = UIImage(size: size, colorsArr: colors)

        XCTAssertNotNil(gradientImage)
    }

    func testGradientInitializerWithVerySmallSize() {
        // Note: Zero size causes UIGraphicsBeginImageContext to throw an exception
        // Test with a very small but valid size instead
        let size = CGSize(width: 1, height: 1)
        let colors: [CGColor?] = [UIColor.red.cgColor, UIColor.blue.cgColor]

        let gradientImage = UIImage(size: size, colorsArr: colors)

        // Even a 1x1 image should be created successfully
        XCTAssertNotNil(gradientImage, "Small size should still create valid image")
    }

    // MARK: - fromCIImage Tests

    func testFromCIImageWithValidImage() {
        let ciImage = CIImage(color: .red).cropped(to: CGRect(x: 0, y: 0, width: 100, height: 100))
        let baseImage = createTestImage(size: CGSize(width: 100, height: 100))

        let convertedImage = baseImage.fromCIImage(inputImage: ciImage)

        XCTAssertNotNil(convertedImage, "Should convert valid CIImage to UIImage")
    }

    func testFromCIImagePreservesSize() {
        let rect = CGRect(x: 0, y: 0, width: 150, height: 75)
        let ciImage = CIImage(color: .blue).cropped(to: rect)
        let baseImage = createTestImage(size: CGSize(width: 10, height: 10))

        let convertedImage = baseImage.fromCIImage(inputImage: ciImage)

        XCTAssertNotNil(convertedImage)
        XCTAssertEqual(convertedImage!.size.width, rect.width, accuracy: 0.1)
        XCTAssertEqual(convertedImage!.size.height, rect.height, accuracy: 0.1)
    }

    // MARK: - Helper Methods

    private func createTestImage(size: CGSize) -> UIImage {
        UIGraphicsBeginImageContext(size)
        let context = UIGraphicsGetCurrentContext()!
        context.setFillColor(UIColor.white.cgColor)
        context.fill(CGRect(origin: .zero, size: size))
        let image = UIGraphicsGetImageFromCurrentImageContext()!
        UIGraphicsEndImageContext()
        return image
    }
}
