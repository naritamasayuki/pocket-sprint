import SwiftUI

struct SettingsView: View {
    @ObservedObject var viewModel: SprintViewModel
    @ObservedObject var settings: SprintSettings

    var body: some View {
        NavigationStack {
            Form {
                Section(header: Text(String(localized: "section_start_sequence"))) {
                    Picker(String(localized: "setting_pocket_countdown"), selection: $settings.pocketCountdownSeconds) {
                        Text("0 s").tag(0)
                        Text("3 s").tag(3)
                        Text("5 s").tag(5)
                        Text("10 s").tag(10)
                    }

                    Toggle(String(localized: "setting_include_on_your_marks"), isOn: $settings.includeOnYourMarks)

                    VStack(alignment: .leading) {
                        HStack {
                            Text(String(localized: "setting_set_hold_duration"))
                            Spacer()
                            Text(String(format: "%.1f s", settings.setHoldDurationSeconds))
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                        Slider(value: $settings.setHoldDurationSeconds, in: 1.0...3.0, step: 0.2)
                    }
                }

                Section(header: Text(String(localized: "section_voice_and_display"))) {
                    Toggle(String(localized: "setting_speak_goal_result"), isOn: $settings.speakGoalResult)
                    Toggle(String(localized: "setting_announce_km_splits"), isOn: $settings.announceLongDistanceSplits)

                    Picker(String(localized: "setting_speed_unit"), selection: $settings.useKilometersPerHour) {
                        Text("km/h").tag(true)
                        Text("m/s").tag(false)
                    }

                    Button {
                        testStartAudio()
                    } label: {
                        Label(String(localized: "button_test_pistol_sound"), systemImage: "speaker.wave.2.fill")
                    }
                }

                Section(
                    header: Text(String(localized: "section_test_mode")),
                    footer: Text(String(localized: "footer_demo_mode"))
                ) {
                    Toggle(String(localized: "setting_demo_mode"), isOn: $settings.isDemoMode)
                }

                Section(header: Text(String(localized: "section_plan_and_purchase"))) {
                    if viewModel.isProUnlocked {
                        Label(String(localized: "status_unlimited_unlocked"), systemImage: "crown.fill")
                            .foregroundStyle(.orange)
                    } else {
                        HStack {
                            Text(String(localized: "status_free_plan"))
                            Spacer()
                            Text(String(format: String(localized: "status_remaining_today_format"), viewModel.remainingFreeRunsToday, UsageLimitService.dailyFreeLimit))
                                .foregroundStyle(.secondary)
                        }

                        Button {
                            viewModel.showPaywall = true
                        } label: {
                            Label(String(localized: "button_upgrade_unlimited"), systemImage: "crown.fill")
                        }
                    }

                    Button {
                        Task {
                            await viewModel.storeService.restorePurchases()
                        }
                    } label: {
                        Text(String(localized: "button_restore_purchases"))
                    }
                }
            }
            .navigationTitle(String(localized: "tab_settings"))
            .sheet(isPresented: $viewModel.showPaywall) {
                PaywallView(storeService: viewModel.storeService)
            }
        }
    }

    private func testStartAudio() {
        viewModel.audioCoach.activateAudioSession()
        Task {
            await viewModel.audioCoach.speakAndWait(String(localized: "voice_set"))
            try? await Task.sleep(for: .milliseconds(700))
            viewModel.audioCoach.playPistolSound()
        }
    }
}
