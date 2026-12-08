//
//  AccountView.swift
//  Kelmteen
//

import SwiftUI
import PhotosUI

/// The user's account and settings (Figma screen 7).
struct AccountView: View {
    @Environment(AppModel.self) private var model
    @State private var isConfirmingSignOut = false
    @State private var isShowingPhotoPicker = false
    @State private var photoSelection: PhotosPickerItem?
    @State private var croppingPhoto: CroppingPhoto?
    @State private var photoErrorMessage: String?
    @State private var isConfirmingDeletion = false
    @State private var isDeleting = false
    @State private var deletionErrorMessage: String?
    @State private var isShowingWidgetTutorial = false
    @State private var isShowingSupportEmail = false
    @Environment(\.openURL) private var openURL
    @AppStorage(AppLanguage.storageKey, store: AppLanguage.store) private var language: AppLanguage = .arabic

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            List {
                if let user = model.currentUser {
                    Section {
                        HStack(spacing: 16) {
                            // Tapping the avatar is the only way to change the photo.
                            Menu {
                                Button("Choose from Photos", systemImage: "photo.on.rectangle") {
                                    isShowingPhotoPicker = true
                                }
                                if user.hasPhoto {
                                    Button("Remove Photo", systemImage: "trash", role: .destructive) {
                                        Task { await removePhoto() }
                                    }
                                }
                            } label: {
                                AvatarView(person: user, size: 64)
                                    .overlay(alignment: .bottomTrailing) {
                                        Image(systemName: "pencil")
                                            .font(.caption.bold())
                                            .foregroundStyle(Color.ink)
                                            .padding(5)
                                            .background(.white, in: .circle)
                                            // Nudges the badge past the corner; guides mirror in right-to-left.
                                            .alignmentGuide(.trailing) { $0[.trailing] - 3 }
                                            .alignmentGuide(.bottom) { $0[.bottom] - 3 }
                                    }
                            }
                            // Borderless keeps the rest of the row from opening the picker.
                            .buttonStyle(.borderless)
                            .accessibilityLabel("Change profile photo")
                            VStack(alignment: .leading, spacing: 2) {
                                Text(user.name)
                                    .font(.title3)
                                    .fontWeight(.semibold)
                                Text(user.phone.leftToRightIsolated)
                                    .font(.subheadline)
                                    .foregroundStyle(Color.ink.opacity(0.6))
                            }
                        }
                        .foregroundStyle(Color.ink)
                        .padding(.vertical, 4)
                    }
                    .accountRowStyle()
                }

                // Preferences
                Section {
                    SectionGap()
                    // Notes always reach the widget; this only controls the extra notification.
                    Toggle(isOn: $model.notificationsEnabled) {
                        AccountRow(title: "Notifications", systemImage: "bell.fill")
                    }
                    // iOS relaunches the app in the new language, which is the only way every
                    // part of the app (back arrow, swipe-back, tab bar) switches correctly.
                    Button {
                        if let settings = URL(string: UIApplication.openSettingsURLString) {
                            openURL(settings)
                        }
                    } label: {
                        HStack {
                            AccountRow(title: "Language", systemImage: "globe")
                            Spacer()
                            Text(verbatim: language.nativeName)
                                .foregroundStyle(Color.ink.opacity(0.6))
                            Image(systemName: "arrow.up.forward.app")
                                .foregroundStyle(Color.ink.opacity(0.5))
                        }
                    }
                    .accessibilityHint(Text("Opens Settings, where you can change the app's language"))
                    Button { isShowingWidgetTutorial = true } label: {
                        AccountRow(title: "Add the Widget", systemImage: "widget.small.badge.plus")
                    }
                }
                .accountRowStyle()

                // Your account
                Section {
                    SectionGap()
                    NavigationLink { EditNameView() } label: {
                        AccountRow(title: "Edit name", systemImage: "textformat")
                    }
                    NavigationLink { EditPhoneView() } label: {
                        AccountRow(title: "Edit phone number", systemImage: "phone.fill")
                    }
                    NavigationLink { BlockedUsersView() } label: {
                        AccountRow(title: "Blocked", systemImage: "nosign")
                    }
                }
                .accountRowStyle()

                // Help and legal
                Section {
                    SectionGap()
                    Button {
                        // Opens the mail app; without one (e.g. the Simulator, or Mail deleted)
                        // show the address so people can still reach us.
                        openURL(KelmteenAPI.supportURL) { accepted in
                            if !accepted { isShowingSupportEmail = true }
                        }
                    } label: {
                        AccountRow(title: "Contact Us", systemImage: "envelope.fill")
                    }
                    Link(destination: KelmteenAPI.termsURL) {
                        AccountRow(title: "Terms", systemImage: "doc.text.fill")
                    }
                    Link(destination: KelmteenAPI.privacyURL) {
                        AccountRow(title: "Privacy Policy", systemImage: "hand.raised.fill")
                    }
                }
                .accountRowStyle()

                Section {
                    SectionGap()
                    Button(role: .destructive) {
                        isConfirmingDeletion = true
                    } label: {
                        HStack {
                            Text("Delete Account")
                            if isDeleting {
                                Spacer()
                                ProgressView()
                            }
                        }
                        .font(.title3)
                        .fontWeight(.semibold)
                    }
                    .disabled(isDeleting)
                }
                .accountRowStyle()
            }
            .listStyle(.plain)
            // Lets the gaps between groups be shorter than a normal row.
            .environment(\.defaultMinListRowHeight, 0)
            .scrollContentBackground(.hidden)
            .background(model.accountColor.ignoresSafeArea())
            .navigationTitle("My Account")
            // Photos only (Live Photos are fine; their still image is used), never videos.
            .photosPicker(
                isPresented: $isShowingPhotoPicker,
                selection: $photoSelection,
                matching: .all(of: [.images, .not(.videos)])
            )
            .task(id: photoSelection) {
                guard let selection = photoSelection else { return }
                // Cleared so picking the same photo again still opens the crop screen.
                photoSelection = nil
                // The picker's People collections show videos despite the filter. Live Photos
                // also include a video, but they have an image too, so they're still allowed.
                let types = selection.supportedContentTypes
                if !types.contains(where: { $0.conforms(to: .image) }),
                   types.contains(where: { $0.conforms(to: .movie) }) {
                    photoErrorMessage = String(appLocalized: "Videos can't be used as a profile photo. Choose a photo instead.")
                    return
                }
                guard let data = try? await selection.loadTransferable(type: PickedImageData.self),
                      let image = await ProfilePhotoProcessing.pickedImage(from: data.data) else {
                    photoErrorMessage = String(appLocalized: "This photo couldn't be opened. Try a different one.")
                    return
                }
                croppingPhoto = CroppingPhoto(image: image)
            }
            .fullScreenCover(item: $croppingPhoto) { photo in
                PhotoCropView(image: photo.image) { jpeg in
                    Task { await setPhoto(jpeg) }
                }
            }
            .alert("Contact Us", isPresented: $isShowingSupportEmail) {
                Button("Copy Email") { UIPasteboard.general.string = KelmteenAPI.supportEmail }
                Button("OK", role: .cancel) {}
            } message: {
                Text("Email us at \(KelmteenAPI.supportEmail)")
            }
            .alert("Delete your account?", isPresented: $isConfirmingDeletion) {
                Button("Cancel", role: .cancel) {}
                Button("Delete", role: .destructive) {
                    Task { await deleteAccount() }
                }
            } message: {
                Text("This permanently deletes your account, friends, notes and photo. It can't be undone.")
            }
            .alert(
                "Couldn't Delete Account",
                isPresented: Binding(
                    get: { deletionErrorMessage != nil },
                    set: { if !$0 { deletionErrorMessage = nil } }
                )
            ) {
                Button("OK") {}
            } message: {
                Text(deletionErrorMessage ?? "")
            }
            .alert(
                "Couldn't Update Photo",
                isPresented: Binding(
                    get: { photoErrorMessage != nil },
                    set: { if !$0 { photoErrorMessage = nil } }
                )
            ) {
                Button("OK") {}
            } message: {
                Text(photoErrorMessage ?? "")
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Sign Out", systemImage: "rectangle.portrait.and.arrow.right") {
                        isConfirmingSignOut = true
                    }
                }
            }
            .fullScreenCover(isPresented: $isShowingWidgetTutorial) {
                WidgetTutorialView { isShowingWidgetTutorial = false }
            }
            .alert("Sign out?", isPresented: $isConfirmingSignOut) {
                Button("Cancel", role: .cancel) {}
                Button("Yes, Sign Out", role: .destructive) { model.signOut() }
            } message: {
                Text("You'll need your phone number to sign back in.")
            }
        }
    }
}

extension AccountView {
    fileprivate func deleteAccount() async {
        isDeleting = true
        defer { isDeleting = false }
        do {
            try await model.deleteAccount()
        } catch {
            deletionErrorMessage = String(appLocalized: "Please check your connection and try again. If it keeps failing, email us at \(KelmteenAPI.supportEmail).")
        }
    }

    fileprivate func setPhoto(_ jpeg: Data) async {
        do {
            try await model.setProfilePhoto(jpeg)
        } catch {
            photoErrorMessage = error.userFacingMessage
        }
    }

    fileprivate func removePhoto() async {
        do {
            try await model.removeProfilePhoto()
        } catch {
            photoErrorMessage = error.userFacingMessage
        }
    }
}

/// Empty space that separates groups of rows; the list itself has no section headers.
private struct SectionGap: View {
    var body: some View {
        Color.clear
            .frame(height: 20)
            .listRowInsets(EdgeInsets())
            .accessibilityHidden(true)
    }
}

private struct AccountRow: View {
    let title: LocalizedStringKey
    let systemImage: String

    var body: some View {
        Label {
            Text(title)
                .font(.title3)
                .fontWeight(.semibold)
        } icon: {
            Image(systemName: systemImage)
                .font(.title2)
        }
        .foregroundStyle(Color.ink)
        .padding(.vertical, 6)
    }
}

private extension AppModel {
    /// The account page uses the user's assigned color as its background.
    var accountColor: Color {
        currentUser?.color.color ?? Color.sky
    }
}

// MARK: - Edit screens

private struct EditNameView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""

    var body: some View {
        Form {
            Section {
                TextField("Name", text: $name)
                    .textContentType(.name)
            } footer: {
                Text("This is how you appear to your friends.")
            }
        }
        .accountFormStyle(model.accountColor)
        .navigationTitle("Edit Name")
        .onAppear { name = model.currentUser?.name ?? "" }
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save", systemImage: "checkmark") {
                    model.updateCurrentUser { $0.name = name.trimmingCharacters(in: .whitespaces) }
                    dismiss()
                }
                .buttonStyle(.glassProminent)
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
    }
}

/// Changes the user's number. Supabase texts a code to the new number, and the number
/// only changes once that code is entered, so nobody can claim a number they don't have.
private struct EditPhoneView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var region = PhoneNumber.defaultRegion
    @State private var phone = ""
    @State private var code = ""
    /// The number (E.164) a code was sent to; nil until then.
    @State private var pendingPhone: String?
    @State private var isWorking = false
    @State private var errorMessage: String?
    @FocusState private var focusedField: Field?

    private enum Field { case code }

    // Codes go out by SMS, so only valid mobile numbers can be used.
    private var newPhone: String? { PhoneNumber.e164(from: phone, region: region, requireMobile: true) }

    var body: some View {
        Form {
            Section {
                PhoneNumberField(region: $region, nationalNumber: $phone, focusesOnAppear: true)
                    .disabled(pendingPhone != nil)
            } footer: {
                Text("Friends find you by your phone number. We'll text a code to the new number to confirm it.")
            }

            if let pendingPhone {
                Section {
                    TextField("123456", text: $code)
                        .environment(\.layoutDirection, .leftToRight)
                        .keyboardType(.numberPad)
                        .textContentType(.oneTimeCode)
                        .focused($focusedField, equals: .code)
                        .onChange(of: code) {
                            code = String(code.westernDigits.filter { $0.isASCII && $0.isNumber }.prefix(6))
                        }
                } header: {
                    Text("Enter the code")
                } footer: {
                    Text("Sent to \(pendingPhone.leftToRightIsolated).")
                }

                Section {
                    Button("Use a different number") {
                        self.pendingPhone = nil
                        code = ""
                        focusedField = nil
                    }
                }
            }
        }
        .accountFormStyle(model.accountColor)
        .navigationTitle("Phone Number")
        .onAppear {
            // Start from the current number, split into its country and national number.
            if let current = model.currentUser?.phone, let parts = PhoneNumber.parts(of: current) {
                region = parts.region
                phone = parts.national
            }
        }
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                if isWorking {
                    ProgressView()
                } else if pendingPhone == nil {
                    Button("Send Code", systemImage: "paperplane.fill") {
                        Task { await sendCode() }
                    }
                    .buttonStyle(.glassProminent)
                    .disabled(newPhone == nil || newPhone == model.currentUser?.phone)
                } else {
                    Button("Verify", systemImage: "checkmark") {
                        Task { await verify() }
                    }
                    .buttonStyle(.glassProminent)
                    .disabled(code.count != 6)
                }
            }
        }
        .alert(
            "Couldn't Change Number",
            isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func sendCode() async {
        guard let newPhone else { return }
        isWorking = true
        defer { isWorking = false }
        do {
            try await model.requestPhoneChange(to: newPhone)
            pendingPhone = newPhone
            focusedField = .code
        } catch {
            errorMessage = error.userFacingMessage
        }
    }

    private func verify() async {
        guard let pendingPhone else { return }
        isWorking = true
        defer { isWorking = false }
        do {
            try await model.confirmPhoneChange(phone: pendingPhone, code: code)
            dismiss()
        } catch {
            errorMessage = error.userFacingMessage
        }
    }
}

/// People the user has blocked, each with an Unblock button.
private struct BlockedUsersView: View {
    @Environment(AppModel.self) private var model
    @State private var personToUnblock: Person?
    @State private var personToReport: Person?
    @State private var errorMessage: String?

    var body: some View {
        List(model.blockedUsers) { person in
            HStack(spacing: 12) {
                AvatarView(person: person, size: 44)
                Text(person.name)
                    .font(.headline)
                Spacer()
                Button("Unblock") { personToUnblock = person }
                    .buttonStyle(.bordered)
                    .tint(Color.ink)
                    .accessibilityLabel("Unblock \(person.name)")
            }
            .foregroundStyle(Color.ink)
            .listRowBackground(Color.white.opacity(0.6))
            .swipeActions {
                Button("Report", systemImage: "exclamationmark.bubble") {
                    personToReport = person
                }
                .tint(.orange)
            }
        }
        .sheet(item: $personToReport) { person in
            ReportView(person: person)
        }
        .overlay {
            if model.blockedUsers.isEmpty {
                ContentUnavailableView(
                    "No Blocked People",
                    systemImage: "nosign",
                    description: Text("People you block show up here.")
                )
                .foregroundStyle(Color.ink)
            }
        }
        .accountFormStyle(model.accountColor)
        .navigationTitle("Blocked")
        .task { await model.refreshBlockedUsers() }
        .alert(
            "Unblock \(personToUnblock?.firstName ?? "")?",
            isPresented: Binding(
                get: { personToUnblock != nil },
                set: { if !$0 { personToUnblock = nil } }
            ),
            presenting: personToUnblock
        ) { person in
            Button("Cancel", role: .cancel) {}
            Button("Unblock") {
                Task {
                    do {
                        try await model.unblock(person)
                    } catch {
                        errorMessage = error.userFacingMessage
                    }
                }
            }
        } message: { _ in
            Text("If you were friends before you blocked them, you'll be friends again.")
        }
        .alert(
            "Couldn't Unblock",
            isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )
        ) {
            Button("OK") {}
        } message: {
            Text(errorMessage ?? "")
        }
    }
}

private extension View {
    /// Rows sit directly on the yellow background, with no cards or separators, as in the design.
    func accountRowStyle() -> some View {
        listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .listSectionSeparator(.hidden)
    }

    func accountFormStyle(_ color: Color) -> some View {
        scrollContentBackground(.hidden)
            .background(color.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    AccountView()
        .environment(AppModel.preview)
}
