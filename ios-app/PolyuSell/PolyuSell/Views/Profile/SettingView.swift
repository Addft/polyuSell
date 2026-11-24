//
//  SettingView.swift
//  PolyuSell
//
//  Created by HUAHUA on 25/11/2026.
//

import SwiftUI
import Supabase

struct SettingView: View {
    var body: some View {
        List {
            Section("Account") {
                NavigationLink("Change Email") {
                    ChangeEmailView()
                }
                NavigationLink("Reset Password") {
                    ResetPasswordView()
                }
            }
        }
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Reset Password

struct ResetPasswordView: View {
    @Environment(AuthManager.self) var authVM
    @Environment(\.dismiss) var dismiss

    @State private var newPassword = ""
    @State private var confirmPassword = ""
    @State private var err = ""
    @State private var isSaving = false

    var body: some View {
        Form {
            Section("New Password") {
                SecureField("New password (min 6)", text: $newPassword)
                    .textContentType(.newPassword)
                SecureField("Confirm new password", text: $confirmPassword)
                    .textContentType(.newPassword)
            }

            if !err.isEmpty {
                Section {
                    Text(err)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            }

            Section {
                Button {
                    Task { await save() }
                } label: {
                    if isSaving {
                        ProgressView().frame(maxWidth: .infinity)
                    } else {
                        Text("Update Password")
                            .frame(maxWidth: .infinity, alignment: .center)
                    }
                }
                .disabled(isSaving || newPassword.isEmpty || confirmPassword.isEmpty)
            } footer: {
                Text("Your account is already verified — no email confirmation needed.")
                    .font(.caption)
            }
        }
        .navigationTitle("Reset Password")
        .navigationBarTitleDisplayMode(.inline)
    }

    func save() async {
        err = ""
        guard newPassword.count >= 6 else {
            err = "Password must be at least 6 characters"
            return
        }
        guard newPassword == confirmPassword else {
            err = "Passwords do not match"
            return
        }

        isSaving = true
        defer { isSaving = false }

        if let error = await authVM.updatePassword(newPassword: newPassword) {
            err = error
        } else {
            dismiss()
        }
    }
}

// MARK: - Change Email

struct ChangeEmailView: View {
    @Environment(AuthManager.self) var authVM
    @Environment(\.dismiss) var dismiss

    @State private var newEmail = ""
    @State private var err = ""
    @State private var info = ""
    @State private var isSaving = false

    var currentEmail: String { authVM.currentUser?.email ?? "—" }

    var body: some View {
        Form {
            Section("Current Email") {
                Text(currentEmail)
                    .foregroundStyle(.secondary)
            }

            Section("New Email") {
                TextField("new@email.com", text: $newEmail)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }

            if !info.isEmpty {
                Section {
                    Text(info)
                        .font(.footnote)
                        .foregroundStyle(.green)
                }
            }

            if !err.isEmpty {
                Section {
                    Text(err)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            }

            Section {
                Button {
                    Task { await save() }
                } label: {
                    if isSaving {
                        ProgressView().frame(maxWidth: .infinity)
                    } else {
                        Text("Send Confirmation Link")
                            .frame(maxWidth: .infinity, alignment: .center)
                    }
                }
                .disabled(isSaving || newEmail.isEmpty)
            } footer: {
                Text("Supabase will send a confirmation link to the new address. Click the link to finish the change. Your old email stays active until you do.")
                    .font(.caption)
            }
        }
        .navigationTitle("Change Email")
        .navigationBarTitleDisplayMode(.inline)
    }

    func save() async {
        err = ""
        info = ""

        let trimmed = newEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        let emailRegex = #/^[A-Z0-9a-z._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$/#

        guard (try? emailRegex.wholeMatch(in: trimmed)) != nil else {
            err = "Invalid email format"
            return
        }
        guard trimmed.lowercased() != currentEmail.lowercased() else {
            err = "This is already your email"
            return
        }

        isSaving = true
        defer { isSaving = false }

        if let error = await authVM.updateEmail(newEmail: trimmed) {
            err = error
        } else {
            info = "Confirmation sent to \(trimmed). Check your inbox."
            newEmail = ""
        }
    }
}
