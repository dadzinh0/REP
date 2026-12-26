# REP V2.4 native design system

REP is a local workout log, with exactly three native tabs: Workout, Program, History. The active workout keeps exercises and their sets in one scrollable list. The V2.3.2 source and approved app icon are the identity baseline.

## Tokens and hierarchy

`REPBrand.red` remains #ED252B. `REPDesign` owns the adaptive pure black/white canvas, native neutral input surface, 16 pt inset, 8 pt spacing, 10 pt input radius, 44 pt minimum touch target, monospaced numerical font and motion durations. Use SF semantic fonts and SF Symbols. Avoid decorative cards, gradients, shadows and exercise artwork. Preserve native sheets, menus, forms and navigation stacks.

Exercise names lead, targets and previous results support, current weights/reps stay directly editable. Completed sets use a filled red circle with recorded reps; pending sets retain an outlined-circle character and accessible status. Actions remain labeled. Errors explain the applicable minimum inline instead of silently correcting manual text. At accessibility text sizes, set controls stack vertically with their full touch areas intact.

`REPAdjustmentButton` remains UIKit UIButton with direct touchUpInside events and 44 × 44 pt frames. Do not replace it with gesture recognizers or shrink it. Native row swipe actions have full swipe disabled. Exercise tools and notes have at least 44 pt target height. Keep progress, apply and dismiss actions near the exercise; explanations expand only on request.

## Motion

The static launch screen uses LaunchBackground (black). A single SwiftUI overlay reuses the approved icon asset without redrawing the logo and fades/moves upward 4 pt over 550 ms, with no loading wait and no touch interception. Active-workout restoration and Reduce Motion bypass it. The native tab bar stays fixed; selected tab content changes opacity from 0.92 to 1 over 180 ms. Each tab retains its own NavigationStack and the app retains one root-owned REPStore. No timer timestamps are changed by navigation or animation.

## Training copy and interaction

Suggestions default on, independently of the preserved opt-in automatic progression preference. Apply changes only pending working sets; keep previous weight dismisses the inline suggestion for the current session. Manual edits take precedence. A fully logged comparable session can support progression or repeated-underperformance advice. Warm-ups, pending and skipped sets cannot count as failures. A logging gap is described as missing logs, never proof of inactivity. Return advice mentions both lower load and fewer working sets, without a soreness or safety guarantee.

Global bar and plate preferences remain available, with per-exercise overrides for different equipment or gyms. Barbell presets offer 17 kg and 20 kg, converted for pounds. Smith and EZ bars have independent configurable starting resistance; unconfigured machines use no invented positive resistance. New adjustments and generated suggestions use available physical loads. Manual loads must respect the minimum and explicit available-weight lists; plate inventory estimates do not invalidate manually recorded loads from an incompletely configured gym. Total loads include the starting resistance once. Historical sessions are never clamped or rewritten to meet new limits.

## Guidance and review

UI Skills MCP was connected and its registry queried before editing. Applied guidance: `wshobson/mobile-ios-design`, `dimillian/swiftui-ui-patterns`, and the native-relevant accessibility/spacing/contrast checks in `rams-design/rams`. Preserve the project's existing ObservableObject architecture instead of a state-management rewrite. `design-taste-frontend` was inspected but is website-specific; its hero layouts, browser gates, hover animations and decorative requirements do not apply to this native iOS app. Playwright cannot render or operate SwiftUI; native XCTest and genuine iPhone 11 simulator attachments are the validation path.
