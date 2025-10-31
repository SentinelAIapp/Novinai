import SwiftUI
import Foundation
#if canImport(UIKit)
import UIKit
#endif

@available(iOS 15.0, macOS 12.0, *)
public struct NovinConsentConfig: Sendable {
    public let learnMoreURL: URL?
    public let privacySettings: PrivacySettings
    
    public init(learnMoreURL: URL? = nil, privacySettings: PrivacySettings = PrivacySettings()) {
        self.learnMoreURL = learnMoreURL
        self.privacySettings = privacySettings
    }
}

@available(iOS 15.0, macOS 12.0, *)
public struct NovinConsentSheet: View {
    let config: NovinConsentConfig
    let onAccept: () -> Void
    let onDecline: () -> Void
    
    @State private var showingPrivacyDetails = false
    
    public init(config: NovinConsentConfig, onAccept: @escaping () -> Void, onDecline: @escaping () -> Void) {
        self.config = config
        self.onAccept = onAccept
        self.onDecline = onDecline
    }
    
    public var body: some View {
        NavigationView {
            VStack(spacing: 24) {
                // Header
                VStack(spacing: 16) {
                    Image(systemName: "shield.checkered")
                        .font(.system(size: 48))
                        .foregroundColor(.blue)
                    
                    Text("Privacy & Security Consent")
                        .font(.title2)
                        .fontWeight(.bold)
                        .multilineTextAlignment(.center)
                    
                    Text("NovinIntelligence SDK requires your consent to process security events and provide intelligent threat assessment.")
                        .font(.body)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                }
                
                // Privacy Details
                VStack(alignment: .leading, spacing: 12) {
                    Text("What we process:")
                        .font(.headline)
                        .fontWeight(.semibold)
                    
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundColor(.green)
                            Text("Security sensor events (motion, door, etc.)")
                                .font(.subheadline)
                        }
                        
                        HStack {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundColor(.green)
                            Text("Temporal patterns and context")
                                .font(.subheadline)
                        }
                        
                        HStack {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundColor(.green)
                            Text("Threat assessment results")
                                .font(.subheadline)
                        }
                    }
                }
                .padding()
                .background(Color.gray.opacity(0.1))
                .cornerRadius(12)
                
                // Data Retention Info
                VStack(alignment: .leading, spacing: 8) {
                    Text("Data handling:")
                        .font(.headline)
                        .fontWeight(.semibold)
                    
                    Text("• Retention: \(config.privacySettings.retentionDays) days maximum")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                    
                    Text("• Persistence: \(config.privacySettings.persistMode.rawValue.capitalized)")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                    
                    Text("• Anonymization: \(config.privacySettings.anonymize ? "Enabled" : "Disabled")")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                .padding()
                .background(Color.gray.opacity(0.1))
                .cornerRadius(12)
                
                Spacer()
                
                // Action Buttons
                VStack(spacing: 12) {
                    Button(action: {
                        // Store consent token
                        let consentToken = UUID().uuidString
                        _ = ConsentManager.shared.setConsent(token: consentToken)
                        onAccept()
                    }) {
                        Text("Agree & Continue")
                            .font(.headline)
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(Color.blue)
                            .cornerRadius(12)
                    }
                    
                    if let url = config.learnMoreURL {
                        Button(action: {
                            showingPrivacyDetails = true
                        }) {
                            Text("Learn More")
                                .font(.subheadline)
                                .foregroundColor(.blue)
                        }
                    }
                    
                    Button(action: onDecline) {
                        Text("Decline")
                            .font(.subheadline)
                            .foregroundColor(.red)
                    }
                }
            }
            .padding()
            .navigationTitle("Privacy Consent")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
        }
        .sheet(isPresented: $showingPrivacyDetails) {
            if let url = config.learnMoreURL {
                SafariView(url: url)
            }
        }
    }
}

#if canImport(UIKit)
@available(iOS 15.0, *)
struct SafariView: UIViewControllerRepresentable {
    let url: URL
    
    func makeUIViewController(context: Context) -> UIViewController {
        let safari = UIViewController()
        // In a real implementation, you'd use SFSafariViewController
        // For now, we'll just show a placeholder
        return safari
    }
    
    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {}
}
#else
@available(macOS 12.0, *)
struct SafariView: View {
    let url: URL
    
    var body: some View {
        Text("Privacy Policy")
            .onTapGesture {
                // Open URL in default browser
                if let url = URL(string: url.absoluteString) {
                    NSWorkspace.shared.open(url)
                }
            }
    }
}
#endif

#if DEBUG
@available(iOS 15.0, macOS 12.0, *)
struct NovinConsentSheet_Previews: PreviewProvider {
    static var previews: some View {
        NovinConsentSheet(
            config: NovinConsentConfig(
                learnMoreURL: URL(string: "https://example.com/privacy"),
                privacySettings: PrivacySettings(requireConsent: true, persistMode: .none, retentionDays: 7, anonymize: true)
            ),
            onAccept: {},
            onDecline: {}
        )
    }
}
#endif
