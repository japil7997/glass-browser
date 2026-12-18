import SwiftUI
import WebKit
import Security

// MARK: - i18n (follows the iPhone's language)
let I: [String: [String: String]] = [
 "ph": ["ko":"검색 또는 웹사이트 이름 입력","en":"Search or enter website name","ja":"検索またはWebサイト名を入力","zh":"搜索或输入网站名称","es":"Buscar o introducir sitio web","de":"Suchen oder Website eingeben","fr":"Rechercher ou saisir un site web"],
 "bm": ["ko":"북마크","en":"Bookmarks","ja":"ブックマーク","zh":"书签","es":"Marcadores","de":"Lesezeichen","fr":"Marque-pages"],
 "hist": ["ko":"기록","en":"History","ja":"履歴","zh":"历史记录","es":"Historial","de":"Verlauf","fr":"Historique"],
 "pw": ["ko":"비밀번호","en":"Passwords","ja":"パスワード","zh":"密码","es":"Contraseñas","de":"Passwörter","fr":"Mots de passe"],
 "dl": ["ko":"다운로드","en":"Downloads","ja":"ダウンロード","zh":"下载","es":"Descargas","de":"Downloads","fr":"Téléchargements"],
 "tabs": ["ko":"탭","en":"Tabs","ja":"タブ","zh":"标签页","es":"Pestañas","de":"Tabs","fr":"Onglets"],
 "nt": ["ko":"새 탭","en":"New Tab","ja":"新規タブ","zh":"新标签页","es":"Nueva pestaña","de":"Neuer Tab","fr":"Nouvel onglet"],
 "savepw": ["ko":"이 사이트의 비밀번호를 저장할까요?","en":"Save password for this site?","ja":"このサイトのパスワードを保存しますか？","zh":"要保存此网站的密码吗？","es":"¿Guardar la contraseña de este sitio?","de":"Passwort für diese Website speichern?","fr":"Enregistrer le mot de passe de ce site ?"],
 "save": ["ko":"저장","en":"Save","ja":"保存","zh":"保存","es":"Guardar","de":"Sichern","fr":"Enregistrer"],
 "later": ["ko":"나중에","en":"Not Now","ja":"今はしない","zh":"暂不","es":"Ahora no","de":"Nicht jetzt","fr":"Pas maintenant"],
 "clear": ["ko":"전체 삭제","en":"Clear All","ja":"すべて消去","zh":"全部清除","es":"Borrar todo","de":"Alle löschen","fr":"Tout effacer"]]
func t(_ k: String) -> String {
    let c = String((Locale.preferredLanguages.first ?? "en").prefix(2))
    return I[k]?[c] ?? I[k]?["en"] ?? k
}
func jq(_ s: String) -> String { String(data: (try? JSONEncoder().encode(s)) ?? Data(), encoding: .utf8) ?? "\"\"" }
let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]

// MARK: - Data
struct Entry: Codable, Identifiable, Hashable { var id = UUID(); var url: String; var title: String; var ts = Date() }
struct Pend: Identifiable { let id = UUID(); var host: String; var user: String; var pw: String }

final class Store: ObservableObject {
    @Published var bm: [Entry] = Store.load("bm") { didSet { Store.save("bm", bm) } }
    @Published var hist: [Entry] = Store.load("hist") { didSet { Store.save("hist", hist) } }
    @Published var dl: [Entry] = Store.load("dl") { didSet { Store.save("dl", dl) } }
    static func load(_ k: String) -> [Entry] {
        UserDefaults.standard.data(forKey: k).flatMap { try? JSONDecoder().decode([Entry].self, from: $0) } ?? []
    }
    static func save(_ k: String, _ v: [Entry]) { UserDefaults.standard.set(try? JSONEncoder().encode(v), forKey: k) }
}

// Passwords live in the iOS Keychain
enum Vault {
    static func q(_ x: [String: Any] = [:]) -> CFDictionary {
        var d: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "gb.cred"]
        x.forEach { d[$0.key] = $0.value }
        return d as CFDictionary
    }
    static func save(_ h: String, _ u: String, _ p: String) {
        let acc = h + "|" + u
        SecItemDelete(q([kSecAttrAccount as String: acc]))
        SecItemAdd(q([kSecAttrAccount as String: acc, kSecValueData as String: Data(p.utf8),
                      kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly]), nil)
    }
    static func all() -> [(String, String)] {
        var r: CFTypeRef?
        SecItemCopyMatching(q([kSecReturnAttributes as String: true, kSecReturnData as String: true,
                               kSecMatchLimit as String: kSecMatchLimitAll]), &r)
        return (r as? [[String: Any]] ?? []).compactMap { d in
            guard let a = d[kSecAttrAccount as String] as? String, let v = d[kSecValueData as String] as? Data else { return nil }
            return (a, String(decoding: v, as: UTF8.self))
        }
    }
    static func find(_ h: String) -> [(String, String)] {
        all().filter { $0.0.hasPrefix(h + "|") }.map { (String($0.0.dropFirst(h.count + 1)), $0.1) }
    }
    static func delete(_ acc: String) { SecItemDelete(q([kSecAttrAccount as String: acc])) }
}

// MARK: - Page script: detects logins and fills saved ones
let jsSrc = """
(()=>{if(window.__gb)return;window.__gb=1;
const post=(t,d)=>webkit.messageHandlers.gb.postMessage(Object.assign({t},d));
const before=pw=>{const a=[...document.querySelectorAll('input')];for(let k=a.indexOf(pw)-1;k>=0;k--){const y=(a[k].type||'text').toLowerCase();if(['text','email','tel'].includes(y)&&(a[k].value||a[k].offsetParent))return a[k]}return null};
let busy=false;
const grab=()=>{const pw=[...document.querySelectorAll('input[type=password]')].find(p=>p.value);if(!pw||busy)return;busy=true;
 const u=before(pw);post('pend',{u:u?u.value:'',p:pw.value});let n=0;
 const iv=setInterval(()=>{if(!document.querySelector('input[type=password]')){clearInterval(iv);busy=false;post('gone',{})}else if(++n>10){clearInterval(iv);busy=false}},700)};
document.addEventListener('submit',grab,true);
document.addEventListener('keydown',e=>{if(e.key==='Enter')grab()},true);
document.addEventListener('click',e=>{if(e.target.closest&&e.target.closest('button,input[type=submit],[role=button],a'))grab()},true);
window.__gbFill=(u,p)=>{const pw=document.querySelector('input[type=password]');if(!pw)return;
 const set=(el,v)=>{Object.getOwnPropertyDescriptor(HTMLInputElement.prototype,'value').set.call(el,v);el.dispatchEvent(new Event('input',{bubbles:true}));el.dispatchEvent(new Event('change',{bubbles:true}))};
 const x=before(pw);if(x)set(x,u);set(pw,p)};
})();
"""

final class Msg: NSObject, WKScriptMessageHandler {
    weak var t: Tab?
    func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) { t?.handle(m) }
}

// MARK: - Tab
final class Tab: NSObject, ObservableObject, Identifiable, WKNavigationDelegate, WKUIDelegate, WKDownloadDelegate {
    let id = UUID()
    let wv: WKWebView
    unowned let b: Browser
    @Published var url: URL?
    @Published var title = ""
    @Published var back = false
    @Published var fwd = false
    @Published var prog = 0.0
    var pending: Pend?
    var obs: [NSKeyValueObservation] = []
    var dest: [ObjectIdentifier: URL] = [:]

    init(_ b: Browser, _ u: URL?) {
        let c = WKWebViewConfiguration()
        let m = Msg()
        c.userContentController.addUserScript(WKUserScript(source: jsSrc, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        c.userContentController.add(m, name: "gb")
        let w = WKWebView(frame: .zero, configuration: c)
        self.wv = w; self.b = b
        super.init()
        m.t = self
        w.navigationDelegate = self; w.uiDelegate = self; w.allowsBackForwardNavigationGestures = true
        obs = [w.observe(\.url) { [weak self] w, _ in self?.url = w.url },
               w.observe(\.title) { [weak self] w, _ in self?.title = w.title ?? "" },
               w.observe(\.canGoBack) { [weak self] w, _ in self?.back = w.canGoBack },
               w.observe(\.canGoForward) { [weak self] w, _ in self?.fwd = w.canGoForward },
               w.observe(\.estimatedProgress) { [weak self] w, _ in self?.prog = w.estimatedProgress }]
        if let u = u { w.load(URLRequest(url: u)) }
    }

    func load(_ s: String) {
        var v = s.trimmingCharacters(in: .whitespaces)
        if v.isEmpty { return }
        if !v.lowercased().hasPrefix("http") {
            let isHost = (!v.contains(" ") && v.contains(".")) || v.hasPrefix("localhost")
            v = isHost ? "https://" + v : "https://www.google.com/search?q=" + (v.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? v)
        }
        if let u = URL(string: v) { wv.load(URLRequest(url: u)) }
    }

    func handle(_ m: WKScriptMessage) {
        guard let d = m.body as? [String: Any], let ty = d["t"] as? String else { return }
        if ty == "pend", let h = wv.url?.host, let p = d["p"] as? String, !p.isEmpty {
            let u = d["u"] as? String ?? ""
            if !Vault.find(h).contains(where: { $0.0 == u && $0.1 == p }) { pending = Pend(host: h, user: u, pw: p) }
        } else if ty == "gone", let p = pending { pending = nil; b.ask = p }
    }

    func webView(_ w: WKWebView, didFinish _: WKNavigation!) {
        if let u = w.url, u.scheme?.hasPrefix("http") == true, b.store.hist.first?.url != u.absoluteString {
            b.store.hist.insert(Entry(url: u.absoluteString, title: w.title ?? ""), at: 0)
            if b.store.hist.count > 2000 { b.store.hist.removeLast() }
        }
        w.evaluateJavaScript("!!document.querySelector('input[type=password]')") { [weak self] r, _ in
            guard let s = self else { return }
            if (r as? Bool) == true {
                s.pending = nil
                if let h = w.url?.host, let c = Vault.find(h).first { w.evaluateJavaScript("__gbFill(\(jq(c.0)),\(jq(c.1)))") }
            } else if let p = s.pending { s.pending = nil; s.b.ask = p }
        }
    }

    // Downloads -> app's Documents folder (visible in the Files app)
    func webView(_ w: WKWebView, decidePolicyFor a: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        decisionHandler(a.shouldPerformDownload ? .download : .allow)
    }
    func webView(_ w: WKWebView, decidePolicyFor r: WKNavigationResponse, decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        decisionHandler(r.canShowMIMEType ? .allow : .download)
    }
    func webView(_ w: WKWebView, navigationAction: WKNavigationAction, didBecome d: WKDownload) { d.delegate = self }
    func webView(_ w: WKWebView, navigationResponse: WKNavigationResponse, didBecome d: WKDownload) { d.delegate = self }
    func download(_ d: WKDownload, decideDestinationUsing r: URLResponse, suggestedFilename: String, completionHandler: @escaping (URL?) -> Void) {
        var u = docs.appendingPathComponent(suggestedFilename); var i = 1
        while FileManager.default.fileExists(atPath: u.path) { u = docs.appendingPathComponent("(\(i)) " + suggestedFilename); i += 1 }
        dest[ObjectIdentifier(d)] = u
        completionHandler(u)
    }
    func downloadDidFinish(_ d: WKDownload) {
        if let u = dest[ObjectIdentifier(d)] { b.store.dl.insert(Entry(url: u.lastPathComponent, title: u.lastPathComponent), at: 0) }
    }
    func webView(_ w: WKWebView, createWebViewWith c: WKWebViewConfiguration, for a: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let u = a.request.url { b.open(u) }
        return nil
    }
}

final class Browser: ObservableObject {
    let store = Store()
    @Published var tabs: [Tab] = []
    @Published var cur = 0
    @Published var ask: Pend?
    init() { open(URL(string: "https://www.google.com")) }
    var tab: Tab { tabs[cur] }
    func open(_ u: URL?) { tabs.append(Tab(self, u)); cur = tabs.count - 1 }
    func close(_ i: Int) {
        tabs.remove(at: i)
        if tabs.isEmpty { open(URL(string: "https://www.google.com")) }
        cur = min(cur, tabs.count - 1)
    }
}

// MARK: - Views
struct WebHost: UIViewRepresentable {
    let wv: WKWebView
    func makeUIView(context: Context) -> WKWebView { wv }
    func updateUIView(_ v: WKWebView, context: Context) {}
}

struct Page: View {
    @ObservedObject var tab: Tab
    @ObservedObject var b: Browser
    @State var text = ""
    @FocusState var focus: Bool
    @State var showLib = false
    @State var showTabs = false
    var host: String { tab.url?.host?.replacingOccurrences(of: "www.", with: "") ?? "" }
    var marked: Bool { b.store.bm.contains { $0.url == tab.url?.absoluteString } }
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                TextField(t("ph"), text: $text).focused($focus)
                    .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.webSearch)
                    .multilineTextAlignment(focus ? .leading : .center)
                    .padding(.horizontal, 12).frame(height: 36)
                    .background(Color.gray.opacity(0.18), in: RoundedRectangle(cornerRadius: 10))
                    .onSubmit { tab.load(text); focus = false }
                Button { tab.wv.reload() } label: { Image(systemName: "arrow.clockwise") }
            }.padding(.horizontal, 12).padding(.vertical, 8)
            ProgressView(value: tab.prog).opacity(tab.prog < 1 ? 1 : 0)
            WebHost(wv: tab.wv)
            HStack {
                Button { tab.wv.goBack() } label: { Image(systemName: "chevron.left") }.disabled(!tab.back)
                Spacer()
                Button { tab.wv.goForward() } label: { Image(systemName: "chevron.right") }.disabled(!tab.fwd)
                Spacer()
                Button {
                    guard let u = tab.url?.absoluteString else { return }
                    if marked { b.store.bm.removeAll { $0.url == u } } else { b.store.bm.insert(Entry(url: u, title: tab.title), at: 0) }
                } label: { Image(systemName: marked ? "star.fill" : "star") }
                Spacer()
                Button { showLib = true } label: { Image(systemName: "book") }
                Spacer()
                Button { showTabs = true } label: { Image(systemName: "square.on.square") }
            }.font(.title3).padding(.horizontal, 24).padding(.vertical, 10).background(.bar)
        }
        .onAppear { text = host }
        .onChange(of: tab.url) { _ in if !focus { text = host } }
        .onChange(of: focus) { f in text = f ? (tab.url?.absoluteString ?? "") : host }
        .sheet(isPresented: $showLib) { Library(b: b) }
        .sheet(isPresented: $showTabs) { Tabs(b: b) }
    }
}

struct Library: View {
    @ObservedObject var b: Browser
    @Environment(\.dismiss) var dismiss
    @State var seg = 0
    @State var pws: [String] = []
    func row(_ e: Entry) -> some View {
        Button { b.tab.load(e.url); dismiss() } label: {
            VStack(alignment: .leading) {
                Text(e.title.isEmpty ? e.url : e.title).lineLimit(1)
                Text(e.url).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
        }.buttonStyle(.plain)
    }
    @ViewBuilder var list: some View {
        switch seg {
        case 0: ForEach(b.store.bm) { row($0) }.onDelete { b.store.bm.remove(atOffsets: $0) }
        case 1: ForEach(b.store.hist) { row($0) }.onDelete { b.store.hist.remove(atOffsets: $0) }
        case 2: ForEach(pws, id: \.self) { Text($0.replacingOccurrences(of: "|", with: " · ")) }
                    .onDelete { i in i.forEach { Vault.delete(pws[$0]) }; pws.remove(atOffsets: i) }
        default: ForEach(b.store.dl) { e in ShareLink(item: docs.appendingPathComponent(e.url)) { Text(e.title) } }
                    .onDelete { b.store.dl.remove(atOffsets: $0) }
        }
    }
    var body: some View {
        NavigationStack {
            VStack {
                Picker("", selection: $seg) {
                    Text(t("bm")).tag(0); Text(t("hist")).tag(1); Text(t("pw")).tag(2); Text(t("dl")).tag(3)
                }.pickerStyle(.segmented).padding()
                List { list }.listStyle(.plain)
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if seg == 1 { Button(t("clear")) { b.store.hist = [] } }
                }
                ToolbarItem(placement: .confirmationAction) { Button { dismiss() } label: { Image(systemName: "xmark") } }
            }
        }.onAppear { pws = Vault.all().map { $0.0 } }
    }
}

struct Tabs: View {
    @ObservedObject var b: Browser
    @Environment(\.dismiss) var dismiss
    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150))], spacing: 12) {
                    ForEach(Array(b.tabs.enumerated()), id: \.element.id) { i, tb in
                        ZStack(alignment: .topTrailing) {
                            Button { b.cur = i; dismiss() } label: {
                                VStack(alignment: .leading) {
                                    Text(tb.title.isEmpty ? t("nt") : tb.title).lineLimit(2)
                                    Text(tb.url?.host ?? "").font(.caption).foregroundStyle(.secondary)
                                }
                                .padding().frame(maxWidth: .infinity, minHeight: 90, alignment: .topLeading)
                                .background(i == b.cur ? Color.accentColor.opacity(0.25) : Color.gray.opacity(0.15),
                                            in: RoundedRectangle(cornerRadius: 12))
                            }.buttonStyle(.plain)
                            Button { b.close(i) } label: { Image(systemName: "xmark.circle.fill") }.padding(6)
                        }
                    }
                }.padding()
            }
            .navigationTitle(t("tabs"))
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { b.open(URL(string: "https://www.google.com")); dismiss() } label: { Image(systemName: "plus") }
                }
            }
        }
    }
}

@main struct GBApp: App { var body: some Scene { WindowGroup { Root() } } }

struct Root: View {
    @StateObject var b = Browser()
    var body: some View {
        Page(tab: b.tab, b: b).id(b.tab.id)
            .alert(t("savepw"), isPresented: Binding(get: { b.ask != nil }, set: { if !$0 { b.ask = nil } }), presenting: b.ask) { a in
                Button(t("save")) { Vault.save(a.host, a.user, a.pw) }
                Button(t("later"), role: .cancel) {}
            } message: { a in Text(a.host) }
    }
}
