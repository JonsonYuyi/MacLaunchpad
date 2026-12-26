// SPDX-License-Identifier: GPL-3.0-only
import AppKit
func checkAnimation(_ delegate: Delegate) {}

func ink(_ n: Int) -> NSColor {
    NSColor(srgbRed: CGFloat(n >> 16)/255, green: CGFloat((n >> 8)&255)/255, blue:CGFloat(n&255)/255, alpha:1)
}
let colors = [(0x5acaff,0x2162f3),(0xff9a72,0xe1455d),(0x78e3c1,0x069688),(0xa593ff,0x6455d6),
              (0x495673,0x111827),(0xffcf60,0xfc732f),(0xff799c,0xc12585),(0x8ee0fb,0x0570a5)]
func tile(_ i: Int) -> NSImage {
    NSImage(size:NSSize(width:128,height:128), flipped:false) { _ in
        let shape = NSBezierPath(roundedRect:NSRect(x:12,y:12,width:104,height:104), xRadius:24, yRadius:24)
        let p = colors[(i%8)]
        let shadow=NSShadow()
        shadow.shadowColor=NSColor.black.withAlphaComponent(0.38)
        shadow.shadowOffset=NSSize(width:0,height:-2)
        shadow.shadowBlurRadius=4
        NSGraphicsContext.saveGraphicsState()
        shadow.set();ink(p.1).setFill();shape.fill()
        NSGraphicsContext.restoreGraphicsState()
        NSGradient(starting:ink(p.0),ending:ink(p.1))!.draw(in:shape,angle:-85)
        let white=NSColor.white
        white.setFill();white.setStroke()
        func line(_ points:[(CGFloat,CGFloat)], width:CGFloat=6) {
            let b = NSBezierPath()
            for (j,pt) in points.enumerated() {
                if j == 0 {b.move(to:NSPoint(x:pt.0,y:pt.1))} else {b.line(to:NSPoint(x:pt.0,y:pt.1))}
            }
            b.lineCapStyle = .round; b.lineJoinStyle = .round; b.lineWidth=width;b.stroke()
        }
        func dot(_ x:CGFloat,_ y:CGFloat,_ r:CGFloat,_ solid:Bool=true){
            let b = NSBezierPath(ovalIn:NSRect(x:x-r,y:y-r,width:2*r,height:2*r))
            b.lineWidth=5
            if solid {b.fill()} else {b.stroke()}
        }
        func box(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ r:CGFloat=6){
            NSBezierPath(roundedRect:NSRect(x:x,y:y,width:w,height:h),xRadius:r,yRadius:r).fill()
        }
        func text(_ t:String,_ size:CGFloat,_ y:CGFloat) {
            let a: [NSAttributedString.Key:Any] = [.font:NSFont.systemFont(ofSize:size,weight:.semibold),.foregroundColor:white]
            let s=(t as NSString).size(withAttributes:a)
            (t as NSString).draw(at:NSPoint(x:64-s.width/2,y:y-s.height/2),withAttributes:a)
        }
        switch i%23 {
        case 0:
            dot(64,64,33,false);line([(47,43),(57,71),(82,85),(72,57),(47,43)],width:4);dot(64,64,4)
        case 1:
            box(30,40,68,48,8);ink(p.1).setStroke();line([(31,83),(64,59),(97,83)],width:4)
        case 2:
            box(32,42,64,46,19);line([(51,47),(44,35),(66,46)]);ink(p.1).setFill()
            for x in [49,64,79] {dot(CGFloat(x),65,3.6)}
        case 3:
            for (n,h) in [9,18,28,37,22,14,7].enumerated(){let x = CGFloat(34+n*10);line([(x,64-CGFloat(h)),(x,64+CGFloat(h))],width:6)}
        case 4:
            dot(64,64,33,false);dot(64,64,4);line([(64,86),(64,64),(80,55)],width:5)
        case 5:
            box(35,30,58,68,7);ink(p.1).setStroke()
            for (n,l) in [33,26,30,19].enumerated(){let y=CGFloat(83-12*n);line([(47,y),(47+CGFloat(l),y)],width:4)}
        case 6:
            for n in 0..<8 {let a=CGFloat(n)*CGFloat.pi/4;NSColor.white.withAlphaComponent(0.75).setFill();dot(64+18*cos(a),64+18*sin(a),13)}
            ink(p.1).setFill();dot(64,64,10)
        case 7:
            dot(70,77,17);line([(31,50),(44,59),(67,46),(82,57),(96,50)],width:5);line([(41,36),(58,38),(69,34),(87,39)],width:4)
        case 8:
            for n in 0..<3 {let y=CGFloat(43+n*21);line([(36,y),(92,y)],width:4);dot([73.0,49,79][n],y,7)}
        case 9:
            text("23",47,56);line([(40,89),(88,89)],width:6)
        case 10:
            dot(64,64,32,false);line([(48,64),(59,53),(81,77)],width:7)
        case 11:
            line([(42,91),(90,64),(42,37),(42,91)])
        case 12:
            line([(36,84),(55,65),(36,46)],width:7);line([(62,46),(89,46)])
        case 13:
            for n in 0...2 {let y=CGFloat(31+10*n);let x=CGFloat(35+22*n);box(x,34,14,y,4)}
        case 14:
            dot(52,59,17); dot(69,72,19);dot(83,58,14);box(49,44,36,20)
        case 15:
            dot(64,64,15);for n in 0..<8 {let a=CGFloat(n)*CGFloat.pi/4;line([(64+24*cos(a),64+24*sin(a)),(64+34*cos(a),64+34*sin(a))],width:5)}
        case 16:
            line([(35,85),(51,90),(64,84),(78,90),(93,85),(93,42),(78,46),(64,39),(51,46),(35,42),(35,85)],width:4)
            line([(64,83),(64,42)],width:4)
        case 17:
            dot(57,69,22,false);line([(74,52),(93,33)],width:8)
        case 18:
            line([(36,55),(64,92),(92,55),(64,36),(36,55)]);dot(64,60,7)
        case 19:
            text("Aa",41,64)
        case 20:
            dot(64,64,28,false);dot(64,64,13,false);dot(64,64,4);dot(91,89,5)
        case 21:
            line([(32,42),(52,70),(65,57),(79,79),(98,42),(32,42)],width:5);dot(45,84,8)
        default:
            line([(55,48),(55,86),(88,94),(88,55)]);dot(46,45,10);dot(79,52,10)
        }
        return true
    }
}

// Sample data only. Do not load the user’s layout or desktop image.
@MainActor func renderGallery() throws {
    let application = NSApplication.shared
    application.setActivationPolicy(.accessory)
    guard Bundle.main.bundleIdentifier == "io.github.jonsonyuyi.MacLaunchpad.gallery" else {
        fatalError("Use Tools/gallery.sh to run the isolated gallery")
    }
    AppLanguage.current = .system
    let language = AppLanguage.system.resolved
    precondition(language.rawValue == CommandLine.arguments.last, "Unexpected language: \(Bundle.main.preferredLocalizations)")
    let screen = NSScreen.main!
    let path = URL(fileURLWithPath:FileManager.default.currentDirectoryPath)
    let output = path.appendingPathComponent("docs/images")
    let fixture = path.appendingPathComponent(".build/gallery.app")
    try FileManager.default.createDirectory(at: fixture, withIntermediateDirectories: true)
    var layout = Layout()
    var art: [String:NSImage]=[:]
    func add(_ id: String,_ name: String,_ n: Int) {
        layout.apps[id]=Application(name:name,path:fixture.path,bundleID:nil)
        art[id]=tile(n)
    }
    let names = ["Compass","Inbox","Chat","Waveform","Clock","Notes","Bloom","Tide","Mixer","Calendar","Tasks","Player","Terminal","Charts","Cloud","Sunlight","Books","Look Up","Prism","Type","Lens","Trails","Music","Explore","Post","Messages","Radio","Timer","Notebook","Gallery","Atlas","Controls","Today","Lists","Cinema","Shell","Graphs","Sky","Forecast","Library","Find","Vector","Fonts","Capture","Parks","Scores","Browse","Courier","Team","Audio","Focus","Notepad","Garden","Ocean","Mix","Planner","Check","Films","Console","Data","Files","Light","Reader","Inspect","Quartz","Editor","Photo","Maps","Synth"]
    for (n,name) in names.enumerated() { add(String(n),name,n) }
    func folder(_ id:String, _ name:String,_ items:[Int]){
        layout.folders[id]=Folder(name:name,pages:[items.map(String.init)])
    }
    folder("studio","Studio",[18,19,20,41,42,43,65,66,64,67,68])
    folder("tools","Utilities",[27,31,35,36,39,40,50,54,55,56])
    folder("listen","Audio",[26,45,49])
    layout.pages=[["0","1","2","9","10","5","studio","6","3","22","11","4","16","15","7","12","13","17","8","tools","14","21","listen","38","34","37","28","32"]]
    layout.pages.append(layout.apps.keys.filter{!layout.visibleApps.contains($0)}.sorted())
    try layout.check()
    let board = Board(frame: NSRect(origin:.zero,size:screen.frame.size), model:layout,store:Store(directory:fixture))
    let window = LaunchWindow(contentRect:screen.frame,styleMask:.borderless,backing:.buffered,defer:false)
    window.contentView = board
    board.prepare(screen)
    board.art.configureSample(art)
    board.backdrop.picture = NSImage(size:board.bounds.size,flipped:false){ r in
        NSGradient(colors:[ink(0x122967),ink(0x362b87),ink(0x4a2167)])!.draw(in:r,angle:40)
        for (x,y,rx,ry,hex) in [(0.10,0.1,0.70,0.64,0x0087aa),(0.08,0.92,0.78,0.72,0x288cdf),(0.95,0.9,0.52,0.88,0x972783),(0.98,0.03,0.86,0.62,0xfd7452),(0.34,0.0,0.7,0.3,0x161c4a)] {
            let color = ink(hex)
            let c = NSGraphicsContext.current!.cgContext
            c.saveGState()
            c.translateBy(x:x*r.width, y:y*r.height)
            c.scaleBy(x:rx*r.width, y:ry*r.height)
            let colors=[color.cgColor,color.withAlphaComponent(0.55).cgColor,color.withAlphaComponent(0).cgColor]
            let gradient=CGGradient(colorsSpace:CGColorSpace(name:CGColorSpace.sRGB),colors:colors as CFArray,locations:[0,0.5,1])!
            c.drawRadialGradient(gradient, startCenter:.zero, startRadius:0, endCenter:.zero, endRadius:1, options:[])
            c.restoreGState()
        }
        return true
    }
    func capture(_ name: String) throws {
        board.layoutSubtreeIfNeeded()
        board.displayIfNeeded()
        let r = board.bounds
        let rep = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:Int(r.width),pixelsHigh:Int(r.height),bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        rep.size = r.size
        board.cacheDisplay(in:r,to:rep)
        let data = rep.representation(using:.png,properties:[:])!
        try data.write(to:output.appendingPathComponent(name+".png"))
        print("rendered",name,rep.pixelsWide,rep.pixelsHigh)
    }
    try capture(language == .english ? "home-en" : "home")
    if language == .simplifiedChinese {
        checkLanguageUI(board)
        return
    }
    board.showFolder("studio")
    try capture("folder")
    board.reset()
    board.search.field.stringValue="Note"
    board.updateSearch()
    try capture("search")
    checkLanguageUI(board)
}
