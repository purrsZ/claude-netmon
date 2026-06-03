import AppKit

let S: CGFloat = 1024
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(S), pixelsHigh: Int(S),
                          bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                          colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let ctx = NSGraphicsContext.current!.cgContext

// 圆角方底(squircle 风格)+ 深色渐变
let margin: CGFloat = 84
let rect = CGRect(x: margin, y: margin, width: S - 2 * margin, height: S - 2 * margin)
let corner = rect.width * 0.225
let card = NSBezierPath(roundedRect: rect, xRadius: corner, yRadius: corner)

NSGraphicsContext.saveGraphicsState()
card.addClip()
let grad = NSGradient(colors: [
    NSColor(srgbRed: 0.17, green: 0.19, blue: 0.22, alpha: 1),
    NSColor(srgbRed: 0.085, green: 0.095, blue: 0.11, alpha: 1)])!
grad.draw(in: rect, angle: -90)
NSGraphicsContext.restoreGraphicsState()

// 细高光描边
card.lineWidth = 2.5
NSColor(white: 1, alpha: 0.08).setStroke()
card.stroke()

// 绿色延迟脉冲波形
let left = rect.minX + 80, right = rect.maxX - 80
let w = right - left, mid = S / 2
func px(_ f: CGFloat) -> CGFloat { left + w * f }
let pts: [CGPoint] = [
    CGPoint(x: left,      y: mid),
    CGPoint(x: px(0.30),  y: mid),
    CGPoint(x: px(0.42),  y: mid - 58),
    CGPoint(x: px(0.50),  y: mid + 152),
    CGPoint(x: px(0.60),  y: mid - 98),
    CGPoint(x: px(0.70),  y: mid),
    CGPoint(x: right,     y: mid),
]
let pulse = NSBezierPath()
pulse.move(to: pts[0])
for p in pts.dropFirst() { pulse.line(to: p) }
pulse.lineWidth = 50
pulse.lineCapStyle = .round
pulse.lineJoinStyle = .round

let green = NSColor(srgbRed: 0.29, green: 0.84, blue: 0.46, alpha: 1)
ctx.setShadow(offset: .zero, blur: 34, color: green.withAlphaComponent(0.55).cgColor)
green.setStroke()
pulse.stroke()
ctx.setShadow(offset: .zero, blur: 0, color: nil)

// 右端状态圆点(呼应 HUD 的健康灯)
let dotR: CGFloat = 30
let dot = NSBezierPath(ovalIn: CGRect(x: right - dotR, y: mid - dotR, width: dotR * 2, height: dotR * 2))
ctx.setShadow(offset: .zero, blur: 26, color: green.withAlphaComponent(0.7).cgColor)
NSColor(srgbRed: 0.42, green: 0.95, blue: 0.55, alpha: 1).setFill()
dot.fill()

NSGraphicsContext.restoreGraphicsState()
let png = rep.representation(using: .png, properties: [:])!
try! png.write(to: URL(fileURLWithPath: "/Users/zwh/claude-netmon/icon_1024.png"))
print("wrote icon_1024.png")
