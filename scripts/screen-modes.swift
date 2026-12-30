// Lists the sharp (HiDPI) modes the build Mac offers, to see whether the pictures can be taken in one.
import CoreGraphics
let options = [kCGDisplayShowDuplicateLowResolutionModes: kCFBooleanTrue] as CFDictionary
let modes = CGDisplayCopyAllDisplayModes(CGMainDisplayID(), options) as? [CGDisplayMode] ?? []
for mode in modes where mode.width >= 1180 || mode.pixelWidth > mode.width {
    print("mode \(mode.width)x\(mode.height) pixels \(mode.pixelWidth)x\(mode.pixelHeight)")
}
