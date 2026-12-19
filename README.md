# Frost

Frost is a lightweight macOS menu bar app for quick app switching.

## Using Frost

Click the solid circle in the menu bar to list running apps. A checkmark identifies the active app. Choose an app to open it through macOS Launch Services. The app decides how to handle a reopen event. For multiple instances at the same path, Frost activates the selected process directly.

- Hover over an app for one second to see its windows. Move into the adjacent panel and click a window to raise it. Use the arrow keys to navigate, Return to select, and Escape to close.
- Window selection requires Accessibility access. On macOS 27, the privacy pane is called System & App Protection Overrides. Ordinary app switching works without this permission.
- Frost uses window titles, document names, selected tabs and window descriptions when available. Unnamed windows show the app, window type and number. The second line provides available details such as size, position and minimized state.
- **Settings** lets you search by name or bundle identifier and choose which running apps appear. Instances with the same bundle identifier share this preference.
- **Quit Frost** removes the menu bar item.

Frost includes regular apps such as Finder, standalone accessory apps in Applications and eligible accessory apps with normal or floating windows. System background processes and windowless nested helpers are filtered out. Some menu bar utilities only respond to their own status item.

## Screenshots from version 0.2

### MenuBar

![MenuBar macOS menubar style](Figures/Menu%20Bar.png)

### Frost

![Frost dropdown after clicking the menu icon](Figures/Frost.png)

### Setting

![Settings panel](Figures/Settings.png)

## DMG install layout

The installer DMG is configured for drag-and-drop install:

- Left: `Frost.app`
- Right: `Applications`

## Project layout

The Swift sources are in `app-swift/Sources/App/`.

- `main.swift` manages the menu, activation and settings.
- `AppCatalog.swift` discovers running apps using one window snapshot per refresh.
- `SwitchPanel.swift` renders the app and window lists.
- `WindowMenu.swift` reads window metadata and raises the selected window.
- `VisibilityStore.swift` persists hidden app identifiers.
- `tests/visibility_store_test.swift` checks visibility preferences and app discovery rules.

## Build, test, and package

Local builds require a code-signing identity named `Frost Local Signing` in the macOS keychain. Keep the same certificate and private key across upgrades. The first switch from an ad hoc build may require granting Accessibility access again. A new certificate with the same name is a different identity.

The packaging script checks both versions against each other's designated code requirements when a certificate-signed copy is installed in `/Applications`. It stops if the identity is missing, ambiguous or incompatible. Local signing does not provide Developer ID distribution or notarization.

Run:

```bash
bash scripts/package_and_test.sh
```

Pipeline steps:

1. Run logic tests.
2. Build Swift app executable.
3. Assemble `.app` bundle.
4. Convert icon and write app metadata.
5. Code sign app.
6. Create DMG with Finder layout.
7. Verify DMG by mounting and checking bundle contents.

Final artifact:

- `dist/Frost.dmg`
