import AppKit
// Vector master, matching the forward-leaning A in the app header.
let rgb = CGColorSpace(name:CGColorSpace.sRGB)!
let c = CGContext(data:nil,width:1024,height:1024,bitsPerComponent:8,bytesPerRow:0,
                  space:rgb,bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue)!
c.translateBy(x:0,y:1024)
c.scaleBy(x:1,y:-1)
func gradient(_ colors:[[CGFloat]], _ a:CGPoint, _ b:CGPoint) {
    let g = CGGradient(colorsSpace:rgb,colors:colors.map{CGColor(colorSpace:rgb,components:$0)!} as CFArray,locations:nil)!
    c.drawLinearGradient(g,start:a,end:b,options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
}
gradient([[0.02,0.82,0.89,1],[0.02,0.56,1,1]],CGPoint(x:140,y:0),CGPoint(x:880,y:1024))
func band(_ xy:[CGFloat],_ color:[CGFloat]) {
    c.beginPath()
    c.move(to:CGPoint(x:xy[0],y:xy[1]))
    for i in stride(from:2,to:xy.count,by:2) { c.addLine(to:CGPoint(x:xy[i],y:xy[i+1])) }
    c.closePath()
    c.setFillColor(CGColor(colorSpace:rgb,components:color)!)
    c.fillPath()
}
let snow:[CGFloat]=[1,1,1,1]
band([122,790,507,220,660,220,877,790,708,790,565,397,313,790],snow)
band([451,671,521,562,766,562,806,671],snow)
// The shoulders follow the tangent of the stone; the feet stay level.
band([146,534,231,399,295,442,233,534],snow)
c.setFillColor(CGColor(colorSpace:rgb,components:snow)!)
c.fillEllipse(in:CGRect(x:251,y:291,width:120,height:120))
let png = NSBitmapImageRep(cgImage:c.makeImage()!).representation(using:.png,properties:[:])!
try png.write(to:URL(fileURLWithPath:CommandLine.arguments[1]))
