import AppKit

// swift showcase.swift assets/showcase
// 只使用该目录中的演示界面图，不读取任何应用数据。
guard CommandLine.arguments.count == 2 else {
    fputs("用法：swift showcase.swift <图片目录>\n", stderr)
    exit(2)
}
let folder = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory:true)
let demoURL = folder.appendingPathComponent("02-token-demo.png")
guard let demo = NSImage(contentsOf:demoURL) else {
    fputs("请先准备 02-token-demo.png 演示界面图。\n", stderr)
    exit(2)
}

func rgb(_ n:Int) -> NSColor {
    NSColor(srgbRed: CGFloat((n >> 16) & 255)/255, green: CGFloat((n >> 8) & 255)/255,
            blue: CGFloat(n & 255)/255, alpha: 1)
}
let ink = rgb(0x191d27), secondary = rgb(0x515862), red = rgb(0xc41032)
let paper = rgb(0xeff0f3), rule = rgb(0xd0d4da), white = rgb(0xffffff)
var height: CGFloat = 0
func box(_ x: CGFloat,_ y: CGFloat,_ w: CGFloat,_ h: CGFloat,_ radius: CGFloat,_ fill: NSColor) {
    fill.setFill()
    NSBezierPath(roundedRect:NSRect(x:x,y:height-y-h,width:w,height:h),xRadius:radius,yRadius:radius).fill()
}
func path(_ points: [(CGFloat,CGFloat)], line: CGFloat, color: NSColor) {
    let p = NSBezierPath()
    p.lineWidth = line
    p.lineCapStyle = .round
    p.lineJoinStyle = .round
    for (i, pair) in points.enumerated() {
        let point = NSPoint(x:pair.0,y:height-pair.1)
        if i == 0 { p.move(to:point) } else { p.line(to:point) }
    }
    color.setStroke()
    p.stroke()
}
func label(_ text:String, x:CGFloat, y:CGFloat, size:CGFloat, _ weight:NSFont.Weight = .regular,
           _ color:NSColor = ink, maxWidth:CGFloat = 1600, right:Bool = false) {
    let f = NSFont.systemFont(ofSize:size, weight:weight)
    let a = NSAttributedString(string:text,attributes:[.font:f,.foregroundColor:color])
    let w = a.size().width
    precondition(w <= maxWidth, "文字超过布局宽度：\(text) (\(w))")
    a.draw(at:NSPoint(x:right ? x-w : x, y:height-y-a.size().height/2))
}
func mark(_ x:CGFloat,_ y:CGFloat,_ size:CGFloat) {
    box(x,y,size,size,size*0.23,red)
    for (i,depth) in [0.27,0.46,0.65].enumerated() {
        box(x+(0.2+0.22*CGFloat(i))*size, y+(0.82-depth)*size,
            0.145*size,depth*size,0.044*size,white)
    }
}
func arrow(x:CGFloat,y:CGFloat) {
    path([(x,y),(x+62,y)],line:2,color:rule)
    path([(x+53,y-8),(x+62,y),(x+53,y+8)],line:2,color:secondary)
}
func raster(_ name: String,_ h:Int,_ paint: () -> Void) throws {
    height = CGFloat(h)
    let bitmap = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:1600,pixelsHigh:h,
         bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,
         bytesPerRow:0,bitsPerPixel:0)!
    let context = NSGraphicsContext(bitmapImageRep:bitmap)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    context.imageInterpolation = .high
    context.shouldAntialias = true
    box(0,0,1600,height,0,paper)
    paint()
    NSGraphicsContext.restoreGraphicsState()
    let bytes = bitmap.representation(using:.jpeg,properties:[.compressionFactor:0.96])!
    try bytes.write(to:folder.appendingPathComponent(name),options:.atomic)
}

try raster("hero-banner.jpg",700) {
    let w:CGFloat = 966
    let h = w * demo.size.height/demo.size.width
    demo.draw(in:NSRect(x:608,y:(700-h)/2,width:w,height:h),from:.zero,operation:.sourceOver,fraction:1)
    mark(70,89,73)
    label("macOS 14+   ·   Apple Silicon",x:166,y:126,size:22,.medium,secondary)
    label("汇芯 token 管家",x:66,y:264,size:69,.bold,ink,maxWidth:540)
    label("8 个工具的 Token 消耗",x:70,y:366,size:35,.semibold,ink,maxWidth:528)
    label("按月、季、年看明细和总计",x:70,y:421,size:35,.semibold,red,maxWidth:528)
    box(72,538,62,4,2,red)
    label("袁六伟 · 台州汇芯",x:70,y:588,size:24,.medium,secondary)
}

try raster("pipeline-architecture.jpg",680) {
    mark(64,47,55)
    label("汇芯 token 管家",x:139,y:75,size:33,.bold)
    label("额度概览与本机用量统计",x:1536,y:75,size:25,.medium,secondary,right:true)
    func lane(_ top: CGFloat, _ number:String, _ title:String, _ note:String,
              _ stages:[(String,String,String)]) {
        box(64,top,1472,194,21,white)
        label(number,x:102,y:top+54,size:21,.bold,red)
        label(title,x:101,y:top+97,size:31,.bold)
        label(note,x:102,y:top+139,size:19,.medium,secondary)
        box(323,top+40,1.5,114,0,rule)
        for (i,step) in stages.enumerated() {
            let x = [374.0,802.0,1225.0][i]
            label(step.0,x:x,y:top+56,size:25,.semibold,ink,maxWidth:300)
            label(step.1,x:x,y:top+103,size:21,.regular,secondary,maxWidth:300)
            label(step.2,x:x,y:top+136,size:21,.regular,secondary,maxWidth:300)
            if i < 2 { arrow(x:x+303,y:top+97) }
        }
    }
    lane(147,"01","额度概览","4 个工具",[
        ("已登录的服务","Codex、Claude Code","Antigravity、WorkBuddy"),
        ("独立同步","分别读取各工具的额度","根据近期消耗估算时长"),
        ("额度卡片","查看剩余比例或积分","了解恢复时间和用量预测")
    ])
    lane(365,"02","Token 消耗","8 个工具",[
        ("本机用量记录","从本机历史记录回填","只统计有 Token 计数的请求"),
        ("去重与汇总","按工具和请求去重","按本机时区统计输入与输出"),
        ("月度、季度、年度","查看各工具明细和总计","可导出 CSV")
    ])
    label("仅统计本机可读取的用量记录，积分和额度百分比不折算成 Token。",x:65,y:617,size:20,.regular,secondary)
    label("袁六伟 · 台州汇芯",x:1535,y:617,size:20,.medium,secondary,right:true)
}
