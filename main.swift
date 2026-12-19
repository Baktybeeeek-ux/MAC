import SwiftUI
import AVFoundation
import IOKit.ps
import UniformTypeIdentifiers

let names = ["Pure Black","Native","Glass","Neon","Sand","Aurora"]
let accents: [Color] = [.mint,.cyan,.orange,.pink,.purple,.blue]

class Model: NSObject, ObservableObject, NSApplicationDelegate, AVAudioPlayerDelegate {
    @Published var open = true
    @Published var notice = false
    @Published var playing = false
    @Published var track = "Choose audio"
    @Published var files = [URL]()
    var player: AVAudioPlayer?
    var panel: NSPanel!
    var status: NSStatusItem!
    var share: NSSharingService?
    var power: Bool?
    var height: CGFloat = 34
    var gap: CGFloat = 180
    var screen: NSScreen { NSScreen.screens.first(where: {$0.safeAreaInsets.top > 0}) ?? NSScreen.screens[0] }

    func applicationDidFinishLaunching(_ notification: Notification) {
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        status.button?.image = NSImage(systemSymbolName:"rectangle.topthird.inset.filled", accessibilityDescription:"Notch")
        status.button?.target = self
        status.button?.action = #selector(toggle)
        panel = NSPanel(contentRect:.zero, styleMask:[.borderless,.nonactivatingPanel], backing:.buffered, defer:false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary]
        panel.hasShadow = false
        setup()
        NotificationCenter.default.addObserver(self,selector:#selector(setup),name:NSApplication.didChangeScreenParametersNotification,object:nil)
        poll()
        Timer.scheduledTimer(withTimeInterval:5,repeats:true){ [weak self] _ in self?.poll() }
        if CommandLine.arguments.contains("--smoke") {
            DispatchQueue.main.asyncAfter(deadline:.now()+0.6) {
                precondition(self.panel.isVisible)
                self.toggle()
                precondition(self.panel.frame.height == self.height)
                self.toggle()
                precondition(self.panel.frame.height > self.height)
                print("Notch window OK")
                NSApp.terminate(nil)
            }
        }
    }
    @objc func setup() {
        height = max(32,screen.safeAreaInsets.top)
        if let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
            gap = right.minX - left.maxX + 8
        }
        let host = NSHostingView(rootView: Content(m:self))
        host.sizingOptions = []
        panel.contentView = host
        resize()
        panel.orderFrontRegardless()
    }
    func resize() {
        let width = open ? (UserDefaults.standard.double(forKey:"width") > 0 ? UserDefaults.standard.double(forKey:"width") : 420) : gap + (playing || notice ? 96 : 54)
        let h = height + (open ? 252 : 0)
        panel.setFrame(NSRect(x:screen.frame.midX-width/2,y:screen.frame.maxY-h,width:width,height:h), display:true)
    }
    @objc func toggle() { open.toggle(); resize() }
    func poll() {
        guard let data = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let source = IOPSGetProvidingPowerSourceType(data)?.takeUnretainedValue() else {return}
        let ac = (source as String) == "AC Power"
        if power == false && ac {
            notice = true
            resize()
            DispatchQueue.main.asyncAfter(deadline:.now()+4){ self.notice=false; self.resize() }
        }
        power = ac
    }
    func choose() {
        let picker = NSOpenPanel()
        picker.allowedContentTypes = [.audio]
        NSApp.activate(ignoringOtherApps:true)
        guard picker.runModal() == .OK, let url = picker.url else { return }
        do {
            player = try AVAudioPlayer(contentsOf:url)
            player?.delegate = self
            track = url.deletingPathExtension().lastPathComponent
            play()
        } catch { NSAlert(error:error).runModal() }
    }
    func play() {
        guard let player else {choose();return}
        if player.isPlaying {player.pause()} else {_ = player.play()}
        playing = player.isPlaying
        resize()
    }
    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        playing = false
        resize()
    }
    func send() {
        share = NSSharingService(named:.sendViaAirDrop)
        if share?.canPerform(withItems:files) == true { share?.perform(withItems:files) }
        else { let a = NSAlert(); a.messageText = "AirDrop unavailable for this selection"; a.runModal() }
    }
}

struct Content: View {
    @ObservedObject var m: Model
    @AppStorage("style") var style = 0
    @AppStorage("accent") var accent = 0
    @AppStorage("radius") var radius = 24.0
    @AppStorage("width") var width = 420.0
    @AppStorage("hover") var hover = false
    @State var targeted = false
    var tint: Color { targeted ? .green : accents[accent] }
    @ViewBuilder var surface: some View {
        switch style {
        case 1: Color(nsColor:.windowBackgroundColor)
        case 2: Rectangle().fill(.ultraThinMaterial)
        case 4: Color(red:0.98,green:0.93,blue:0.83)
        case 5: LinearGradient(colors:[.indigo,.black,.teal.opacity(0.85)],startPoint:.topLeading,endPoint:.bottomTrailing)
        default: Color.black
        }
    }
    var body: some View {
        let shape = UnevenRoundedRectangle(bottomLeadingRadius:radius,bottomTrailingRadius:radius)
        VStack(spacing:0) {
            HStack {
                Image(systemName:m.notice ? "bolt.fill" : m.playing ? "music.note" : "circle.fill").font(.caption)
                Spacer()
                if m.notice { Text("AC").bold() }
                else if m.playing { Image(systemName:"waveform").symbolEffect(.variableColor.iterative) }
                else { Image(systemName:m.open ? "chevron.up" : "chevron.down").font(.caption2) }
            }.foregroundStyle(tint).padding(.horizontal,m.open ? 22 : 10)
                .frame(height:m.height).contentShape(Rectangle()).onTapGesture {m.toggle()}
            if m.open {
                controls.padding(.horizontal,20).frame(height:252,alignment:.top)
            }
        }
        .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.top)
        .background { surface }.clipShape(shape)
        .overlay(shape.strokeBorder(tint,lineWidth:style == 3 || targeted ? 2 : 0))
        .environment(\.colorScheme,style == 4 ? .light : .dark)
        .tint(tint)
        .onHover { if $0 && hover && !m.open {m.toggle()} }
        .onDrop(of:[UTType.fileURL],isTargeted:$targeted){ providers in
            for p in providers {
                p.loadDataRepresentation(forTypeIdentifier:UTType.fileURL.identifier){ data,_ in
                    guard let data, let url = URL(dataRepresentation:data,relativeTo:nil),url.isFileURL else {return}
                    DispatchQueue.main.async {
                        if !m.files.contains(url) { m.files.append(url) }
                        if !m.open {m.toggle()}
                    }
                }
            }
            return true
        }
    }
    var controls: some View {
        VStack(spacing:12) {
            HStack {
                Button(action:m.choose){Label(m.track,systemImage:"music.note.list").lineLimit(1)}.buttonStyle(.plain)
                Spacer()
                Button(action:m.play){Image(systemName:m.playing ? "pause.fill":"play.fill")}.buttonStyle(.borderedProminent)
            }
            HStack {
                Image(systemName:"folder.fill").foregroundStyle(tint)
                if m.files.isEmpty { Text("Drop files here") }
                else {
                    Text(m.files.count == 1 ? m.files[0].lastPathComponent : "\(m.files.count) files").lineLimit(1).onDrag { m.files.first.map { NSItemProvider(object:$0 as NSURL) } ?? NSItemProvider() }
                    Button("Clear"){m.files=[]}.buttonStyle(.plain)
                }
                Spacer()
                Button("AirDrop",action:m.send).disabled(m.files.isEmpty)
            }.padding(11).background(.primary.opacity(0.09),in:RoundedRectangle(cornerRadius:14))
            HStack {
                Picker("Style",selection:$style){ForEach(names.indices,id:\.self){Text(names[$0]).tag($0)}}.labelsHidden().frame(width:135)
                Spacer()
                ForEach(accents.indices,id:\.self){ i in
                    Button {accent=i} label:{ Circle().fill(accents[i]).frame(width:17,height:17).overlay(Circle().strokeBorder(.primary,lineWidth:accent == i ? 2:0)) }.buttonStyle(.plain).accessibilityLabel("Accent \(i+1)")
                }
            }
            HStack {
                Slider(value:$width,in:380...540,step:2){Text("Width")}.onChange(of:width){m.resize()}
                Slider(value:$radius,in:4...36){Text("Corners")}
            }
            Divider()
            HStack {
                Toggle("Hover to open",isOn:$hover)
                Spacer()
                Button("Reset"){style=0;accent=0;width=420;radius=24;hover=false}
                Button("Hide",action:m.toggle)
                Button("Quit"){NSApp.terminate(nil)}
            }.controlSize(.small)
        }
    }
}
let delegate = Model()
let app = NSApplication.shared
app.delegate = delegate
app.run()
