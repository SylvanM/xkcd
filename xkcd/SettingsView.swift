//
//  SettingsView.swift
//  xkcd
//
//  Created by Sylvan Lee Martin on 6/28/26.
//

import SwiftUI

struct SettingsView: View {
    
    @State private var downloadAllAlertIsPresented: Bool = false
    @State private var resetSettingsAlertIsPresented: Bool = false
    
    var body: some View {
        NavigationView {
            VStack {
                List {
                    ForEach(Settings.SettingKey.allCases) { settingKey in
                        SettingItemView(key: settingKey)
                    }
                }
                Button("Download All Comics") {
                    downloadAllAlertIsPresented = true
                }
                .buttonStyle(.bordered)
                .alert(isPresented: $downloadAllAlertIsPresented) {
                    Alert(
                        title: Text("Download Every Comic?"),
                        message: Text("This will save every comic to your phone, which may take up a lot of storage."),
                        primaryButton: .default(Text("Yes"), action: {
                            
                            
                            
                        }),
                        secondaryButton: .cancel(Text("No"))
                    )
                }
                
                Button("Reset to Default Settings", role: .destructive) {
                    resetSettingsAlertIsPresented = true
                }
                .buttonStyle(.bordered)
                .alert(isPresented: $resetSettingsAlertIsPresented) {
                    Alert(
                        title: Text("Reset Settings?"),
                        message: Text("Your settings configuration will be replaced with the default settings"),
                        primaryButton: .destructive(Text("Yes"), action: {
                            Settings.writeDefaults(overwritingUserSettings: true)
                        }),
                        secondaryButton: .cancel(Text("No"))
                    )
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.large)
        }
    }
}

struct DownloadingAllAlert: View {
    
    var body: some View {
        
        Text("Downloading every comic")
            .font(.title)
        
        ProgressView()
        
    }
}

struct SettingItemView: View {
    
    private let key: Settings.SettingKey
    
    @State var settingToggle: Bool
    
    init(key: Settings.SettingKey) {
        self.key = key
        self._settingToggle = State(initialValue: Settings[key])
    }
    
    var body: some View {
        VStack(alignment: .leading) {
            Toggle(Settings.title(forSetting: key), isOn: $settingToggle)
                .onChange(of: settingToggle) { _, newValue in
                    Settings[key] = newValue
                }
            Text(Settings.description(forSetting: key))
                .font(.footnote)
                .foregroundStyle(.gray)
        }
    }
}
