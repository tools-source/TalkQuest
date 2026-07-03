# AutismCommunication

A calm SwiftUI communication-board app for autistic children and caregivers.

## What is included

- Talk Board: large AAC-style cards grouped by Core, Needs, Feelings, People, Actions, and Places. Tapping a card speaks it (or plays its recording) immediately.
- Play tab: two calm, no-fail games designed for autistic children.
  - Match & Say: find the card that matches the target picture, built from the same AAC vocabulary as the Talk Board. Correct matches speak the word aloud and earn a star; wrong taps only wiggle gently — no timers, no error sounds, no losing.
  - Calm Bubbles: a sensory-regulation game with slow drifting bubbles to pop, soft haptics, and gentle colors. Respects the Reduce Motion accessibility setting.
- Caregiver tab: toggles for speech, haptics, card size, celebration intensity, plus custom card creation.
- Offline-first: no account, network, or backend required.

## Run

Open `AutismCommunication.xcodeproj` in Xcode, choose an iPhone or iPad simulator, then run the `AutismCommunication` scheme.

You can also build from Terminal:

```sh
xcodebuild -project AutismCommunication.xcodeproj -scheme AutismCommunication -destination 'generic/platform=iOS Simulator' build
```
