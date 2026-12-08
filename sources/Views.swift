import SwiftUI
import WebKit

// MARK: - Root

struct RootView: View {
    @EnvironmentObject var store: AppStore
    @State private var tab = 0

    var body: some View {
        TabView(selection: $tab) {
            FeedView(vm: store.feed, tabActive: tab == 0)
                .tabItem { Label("Feed", systemImage: "play.rectangle.fill") }
                .tag(0)
            InboxView(vm: store.inbox)
                .tabItem { Label("Inbox", systemImage: "bubble.left.and.bubble.right.fill") }
                .tag(1)
            AccountsView()
                .tabItem { Label("Accounts", systemImage: "person.crop.circle") }
                .tag(2)
        }
        .task { await store.boot() }
    }
}

// MARK: - Feed

struct FeedView: View {
    @ObservedObject var vm: FeedViewModel
    let tabActive: Bool
    @State private var activeID: String?

    var body: some View {
        ZStack(alignment: .top) {
            Color.black.ignoresSafeArea()

            if vm.videos.isEmpty {
                VStack(spacing: 14) {
                    if vm.isLoading {
                        ProgressView().tint(.white)
                    } else {
                        Text("No videos yet.\nLog in on the Accounts tab, then load.")
                            .multilineTextAlignment(.center)
                            .foregroundStyle(.white)
                        Button("Load feed") { Task { await vm.refill() } }
                            .buttonStyle(.borderedProminent)
                    }
                }
            } else {
                ScrollView(.vertical) {
                    LazyVStack(spacing: 0) {
                        ForEach(vm.videos) { v in
                            VideoCard(video: v, isActive: tabActive && activeID == v.id, vm: vm)
                                .containerRelativeFrame([.horizontal, .vertical])
                                .id(v.id)
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollTargetBehavior(.paging)
                .scrollPosition(id: $activeID)
                .scrollIndicators(.hidden)
                .ignoresSafeArea()
                .onAppear { if activeID == nil { activeID = vm.videos.first?.id } }
                .onChange(of: activeID) { _, new in vm.prefetchIfNeeded(currentID: new) }
            }

            if let err = vm.error {
                Text(err)
                    .font(.caption)
                    .padding(8)
                    .background(.red.opacity(0.85), in: RoundedRectangle(cornerRadius: 8))
                    .foregroundStyle(.white)
                    .padding(.top, 50)
                    .padding(.horizontal)
                    .onTapGesture { vm.error = nil }
            }
        }
    }
}

struct VideoCard: View {
    let video: Video
    let isActive: Bool
    @ObservedObject var vm: FeedViewModel
    @StateObject private var pc = PlayerController()

    var body: some View {
        ZStack {
            Color.black
            PlayerView(player: pc.player)
                .onTapGesture(count: 2) { Task { await vm.toggleLike(video) } }
                .onTapGesture { pc.toggle() }

            LinearGradient(colors: [.clear, .black.opacity(0.6)], startPoint: .center, endPoint: .bottom)
                .allowsHitTesting(false)

            VStack {
                Spacer()
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(video.platform.short)
                            .font(.caption2.bold())
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(.white.opacity(0.25), in: Capsule())
                        Text("@\(video.author)").font(.headline)
                        Text(video.caption).font(.subheadline).lineLimit(3)
                    }
                    .foregroundStyle(.white)
                    .shadow(radius: 4)
                    Spacer()
                    VStack(spacing: 22) {
                        ActionButton(icon: video.liked ? "heart.fill" : "heart",
                                     label: "\(video.likeCount)",
                                     tint: video.liked ? .red : .white) {
                            Task { await vm.toggleLike(video) }
                        }
                        ActionButton(icon: video.saved ? "bookmark.fill" : "bookmark",
                                     label: "Save",
                                     tint: video.saved ? .yellow : .white) {
                            Task { await vm.toggleSave(video) }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 100)
            }
        }
        .task {
            await pc.load(video)
            if isActive { pc.play() }
        }
        .onDisappear { pc.unload() }
        .onChange(of: isActive) { _, active in active ? pc.play() : pc.pause() }
    }
}

struct ActionButton: View {
    let icon: String
    let label: String
    let tint: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 30))
                Text(label).font(.caption2)
            }
            .foregroundStyle(tint)
            .shadow(radius: 4)
        }
    }
}

// MARK: - Inbox

struct InboxView: View {
    @EnvironmentObject var store: AppStore
    @ObservedObject var vm: InboxViewModel

    var body: some View {
        NavigationStack {
            List {
                if let err = vm.error {
                    Text(err).font(.caption).foregroundStyle(.red)
                }
                ForEach(vm.conversations) { c in
                    NavigationLink {
                        ChatView(conversation: c, adapter: store.adapter(for: c.platform))
                    } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Text(c.platform.short)
                                    .font(.caption2.bold())
                                    .padding(.horizontal, 5).padding(.vertical, 1)
                                    .background(.gray.opacity(0.2), in: Capsule())
                                Text(c.title).font(c.unread ? .headline : .body)
                            }
                            Text(c.lastMessage).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                }
            }
            .overlay {
                if vm.isLoading && vm.conversations.isEmpty { ProgressView() }
            }
            .navigationTitle("Inbox")
            .refreshable { await vm.load() }
            .task { await vm.load() }
        }
    }
}

struct ChatView: View {
    let conversation: Conversation
    let adapter: any PlatformAdapter
    @State private var messages: [Message] = []
    @State private var draft = ""
    @State private var error: String?

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(messages) { m in
                            HStack {
                                if m.isMine { Spacer(minLength: 40) }
                                Text(m.text)
                                    .padding(10)
                                    .background(m.isMine ? Color.blue : Color(.secondarySystemBackground))
                                    .foregroundStyle(m.isMine ? Color.white : Color.primary)
                                    .clipShape(RoundedRectangle(cornerRadius: 16))
                                if !m.isMine { Spacer(minLength: 40) }
                            }
                            .id(m.id)
                        }
                    }
                    .padding()
                }
                .onChange(of: messages.count) { _, _ in
                    if let last = messages.last { proxy.scrollTo(last.id, anchor: .bottom) }
                }
            }
            if let error { Text(error).font(.caption).foregroundStyle(.red).padding(.horizontal) }
            HStack {
                TextField("Message", text: $draft).textFieldStyle(.roundedBorder)
                Button("Send") { Task { await send() } }
                    .disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding()
        }
        .navigationTitle(conversation.title)
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private func load() async {
        do {
            messages = try await adapter.messages(in: conversation)
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func send() async {
        let text = draft
        draft = ""
        do {
            try await adapter.send(text, to: conversation)
            await load()
        } catch {
            draft = text
            self.error = "Send failed: \(error.localizedDescription)"
        }
    }
}

// MARK: - Accounts / login

struct AccountsView: View {
    @EnvironmentObject var store: AppStore
    @State private var loginPlatform: Platform?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(Platform.allCases) { p in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(p.label).font(.headline)
                                Text(store.loggedIn[p] == true ? "Logged in" : "Not logged in")
                                    .font(.caption)
                                    .foregroundStyle(store.loggedIn[p] == true ? .green : .secondary)
                            }
                            Spacer()
                            Button(store.loggedIn[p] == true ? "Re-login" : "Log in") { loginPlatform = p }
                                .buttonStyle(.bordered)
                        }
                    }
                } footer: {
                    Text("You log in on each platform's own page. This app never sees your password; it only reuses the session cookies stored on this phone. Use secondary accounts while testing.")
                }
            }
            .navigationTitle("Accounts")
            .sheet(item: $loginPlatform) { p in
                NavigationStack {
                    LoginWebView(url: p.loginURL)
                        .navigationTitle(p.label)
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Done") {
                                    loginPlatform = nil
                                    Task { await store.finishedLogin(p) }
                                }
                            }
                        }
                }
            }
        }
    }
}

struct LoginWebView: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.websiteDataStore = .default()
        cfg.defaultWebpagePreferences.preferredContentMode = .desktop
        let web = WKWebView(frame: .zero, configuration: cfg)
        web.customUserAgent = desktopUserAgent
        web.load(URLRequest(url: url))
        return web
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
