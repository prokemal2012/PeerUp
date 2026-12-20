# PeerUp supplied artwork

Updated in place on 20 November 2026. Open `PeerUp.xcodeproj`.

The 10 bundled artwork assets use self-contained SVG files in Xcode data sets. Each file contains the original full-resolution PNG pixels. These files retain the source detail and are raster illustrations inside SVG containers. `BundledArtwork` loads the original pixels for SwiftUI and atlas crops, so Xcode does not ship extra upscaled copies. `Tools/export_asset_svgs.py` verifies the SVGs and regenerates the app icon’s SVG export from the supplied PNG. The iOS icon still uses `AppIcon.appiconset/AppIcon.png`; its SVG export is `Art/AppIcon.svg`.

- Ten larger learning scenes: spring, summer, mountains, river bridge, forest, beach, night, clouds, autumn and winter. Existing worlds remain available.
- Twenty panoramic Pip covers for profiles and discovery cards. The original 4:1 framing keeps Pip visible. Classic presets, existing saved selections and personal uploads are preserved.
- Supplied achievement artwork mapped to the existing earned-badge IDs. Earning rules and saved awards are unchanged.
- Six contextual empty-state illustrations and supplied decorative accents. Illustrations never cover controls or intercept taps.
- The saved-tutor empty state uses the waving pose from `PipScenarios` and places the discovery action directly below it.
- Four discovery cards link to actual course creation, tutor discovery, the learning library and achievements.
- Ten supplied checkpoint frames with complete sparkles, rays, arrow tips and laurels. Native exterior compositing blends the opaque sheet into the scenery while preserving white book pages. Frames use their button-body anchors and fit proportions; circular clipping is removed. Active, completed and locked states remain distinguishable with accessible labels.

`PeerUp/VisualAssets.swift` caches native image frames in an 8 MiB / 80-entry NSCache. Large illustrations are used at their natural proportions; longer roads continue into additional scenes. Foreground lessons are larger, and distant lessons shrink with a 48-point minimum target. Completed lessons leave the active road and remain in the unit’s review history. The final actual lesson uses the flag. Authored road centerlines place checkpoint buttons on each supplied road instead of drawing a different road over the illustration.

`Tools/Visual-Asset-Sources.json` records source hashes and roles. `VisualAssetCatalog.dataset` records crop bounds and road centerlines. `work/visual-kit/update-catalog.py` and `add-checkpoints.py` reproduce the catalog from the supplied sheets.

`Validation/SVG-assets-pixels.json` records the original SVG migration. All 13 images bundled at that time and 86 atlas crops passed. The RGB channel differences were at most 1 out of 255. The subsequent cleanup removed the separate Pip portrait, the retired roadmap button sheet and the unreferenced book illustration from the app bundle.

Current native screenshots are in the sibling `PeerUp-Current-Screens` folder. They use isolated fictional fixtures in the production MainView container; no real account is changed by capturing them. There is no new project folder or ZIP.
