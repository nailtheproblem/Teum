# Work Record — Movement reminders and Teum artwork

- **Date** 2026-12-17 18:34 KST
- **Author and agent** Codex
- **Task type** Feature, artwork and documentation

## Summary

Teum now varies its movement reminders as a session continues. The report shows a coastal railway in daylight or at sunset. The reminder and report icons share the same pixel art style. The README has its own six-bar cover. The project now uses Austin’s Docs Architecture.

## Decisions and rationale

- Preserve the ten-minute follow-up interval and the five-minute break. The first prompt always starts gently, even at a 90-minute goal. Closing a banner, requesting more time and letting it disappear lead to different messages. A provisional break holds an overdue follow-up to avoid nudging someone who may have already stepped away.
- Keep the preview separate. Choosing more time advances the sample immediately. A real prompt can interrupt a preview.
- Bundle two generated scenes without lettering. Live AppKit labels stay selectable by accessibility tools and keep their language and refresh behavior. The first four illustrations in the sheet correspond to the four reminder stages.
- Use five green bars and one coffee-brown bar on the cover to represent an example hour with 50 minutes of work and 10 minutes of rest. The app still defaults to 45 minutes at the desk and a five-minute break. The hourly chart and timeline continue to reflect actual durations.
- Preserve the existing public guides, project license and in-progress settings and localization work. The English documentation template matches the repository language. The TODO index started empty.

## Changed files

- [AGENTS.md](../../AGENTS.md), the [architecture](../01-folder-architecture.md), [specs](../02-specs.md), [product plan](../03-product-plan.md), [TODO index](../todo/00-todo-list.md), [TODO template](../todo/_template.md), [report template](_template.md) and [template license](../licenses/austin-docs-architecture.txt) establish the documentation workflow.
- [FocusSession](../../Sources/FocusSession.swift), [ReminderPrompt](../../Sources/ReminderPrompt.swift), [TeumApp](../../Sources/TeumApp.swift) and [Views](../../Sources/Views.swift) handle deadlines, responses, localized messages, preview actions and the banner.
- [Artwork](../../Sources/Artwork.swift), [ReportLandscape](../../Sources/ReportLandscape.swift), [WorkReport](../../Sources/WorkReport.swift) and [the PNG resources](../../Resources/Artwork/) replace the procedurally drawn scenery and share icons.
- [Makefile](../../Makefile), [packaging](../../Scripts/package.sh) and [CI](../../.github/workflows/ci.yml) include and check the artwork. [Session](../../Tests/FocusSessionTests.swift), [app](../../Tests/AppChecks.swift), [settings](../../Tests/SettingsChecks.swift) and [report](../../Tests/ReportChecks.swift) checks exercise the changes.
- [README](../../README.md), [the guide](../guide.md) and [documentation images](../images/) cover the new behavior.

## Verification

- `make check` passed 627 assertions, two ten-hour simulations, native app build and signing, and widget compilation.
- `make check-ui` passed in an AppKit session using synthetic activity. Verified a real prompt taking precedence over a preview, preview isolation, button responses and layout in English and Korean. Inspected light and dark captures and corrected shading that extended below the report header.
- `make screenshots` refreshed the public screenshots. The cover was rendered separately from local typography and six rectangles, then inspected at desktop and mobile sizes against light and dark backgrounds.
- `make package ARCHIVE=Teum-macOS-universal-preview.zip` produced a local preview. Verified both CPU slices, the ad-hoc signature, SHA-256, license and all three image files in the extracted app.

## Risks and next steps

The build was tested on Apple silicon. The Intel slice was compiled and verified without running it on an Intel Mac. The preview was neither installed over a running app nor published.

## References

- [Austin’s Docs Architecture, English template](https://github.com/nailtheproblem/austin-docs-architecture/tree/e8d4dc46e722b5f9cbcc4ba2e93337b3654aad0c/en)
- [README cover](../images/banner.png), [Korean reminders](../images/reminders-ko.png), [daylight report](../images/report-light.png) and [sunset report](../images/report-dark.png)

<details>
<summary>Artwork prompts for built-in ImageGen</summary>

The supplied seaside train cover was the reference for all three requests. The two scene requests each used the following common text followed by the corresponding lighting instruction.

```text
Image 1 is the edit target. Turn the supplied art into a gorgeous full-bleed panoramic macOS work report background, extremely wide 3:1 aspect ratio, ideally 2016x672. Remove ALL lettering (including the Teum word and subtitle), logos and typography and seamlessly fill with the forest. No text, no marks, no interface, no frame. Preserve the reference's precise art direction, artisanal 16-bit pixel clusters, subtle selective dithering, clean stepped silhouettes, layered atmospheric color, coastal railway, tranquil Japanese seaside, and scene proportions. The left 45 percent of the image must remain a deep, quiet, low contrast navy/teal tree-covered hillside in shadow behind future white text, with no highlights or busy detail there, going from the upper left down to the middle near the bay. Tiny wildflowers and rocks along the lower-left edge only. The right half opens out on bay water with distant islands. Place a charming and precisely drawn single two-car local passenger train in side profile in the lower right quadrant from x=60% to 90%, y=60% to 76% on a continuous level railway bridge with regularly spaced solid piers that rise from water. Correct wheel contact, consistent windows, no distorted rails. Keep the full train comfortably inside the middle 75% of image height. Quiet, clear upper-right sky. No people, no signage, no stray cables or distracting foreground poles. Pure illustration edge to edge.
```

[Daylight](../../Resources/Artwork/day.png)

```text
Change the time of day to a luminous clear late spring morning, with a fresh azure sky, a few sunlit cream pixel clouds, distant layers of periwinkle headlands, bright aquamarine water with scattered pearl-white sun glints, a warm ivory local train with a dark teal band, and sun-kissed green foliage at the bottom edge. The forest on the left still has rich deep shaded blue-green shadows. No sunset, no orange cast. Retain the reference's authentic pixel-art charm and depth.
```

[Sunset](../../Resources/Artwork/dusk.png)

```text
Keep the dusky blue and violet sunset sky, the pink coral edges of the clouds, the glowing apricot sun above the distant islands on the right with soft broken peach reflections on rippled blue water, deep cool foreground shadows and tiny golden windows, closely matching image 1. The lit two-car train in soft ivory and marine blue is the focal point.
```

[Transparent icon sheet](../../Resources/Artwork/icons.png)

```text
Use case: style-transfer. Image 1 is the visual reference. Translate its delightful seaside pixel art world into a transparent UI sprite atlas for the same app. Output one wide 2:1 transparent PNG sprite sheet, exactly FOUR columns and TWO rows of isolated, small, colorful pixel-art object icons of equal visual weight on real transparent alpha. No text at all. A mathematically regular 4x2 grid of equal square cells with no drawn borders or lines, centered exactly at x=12.5%, 37.5%, 62.5%, 87.5%, y=25% and 75%. Each sprite fits entirely within the central 74% of its cell, leaving clear empty transparent padding all around.
Top row left to right: (1) a cozy cream ceramic coffee cup of dark coffee on a teal saucer, handle on the right, two warm steam curls and a coral stripe, (2) a refreshing clear tumbler of blue water with a small yellow lemon wedge on the rim, (3) a SINGLE coral-orange walking sneaker with cream sole and teal accents, bold side view toe to the right, (4) a vivid vermilion ringing twin-bell alarm clock, ivory face, two navy hands, no numbers, little ringing ticks.
Bottom row left to right: (1) a dreamy golden crescent moon with two tiny stars, (2) one sharpened golden wooden pencil angled diagonally, (3) a little pair of blue mountain peaks with ivory snowcaps and pine green foothills, (4) a tiny clean ascending three-bar chart made of three mint teal and orange vertical bars.
Style: beautiful handmade Japanese retro RPG inventory sprites, bold clean stepped square pixels as if each were only 24x24 pixels, strong deep midnight-blue outlines, sunlit honey highlights, marine teal shadows, cream and warm tangerine accents, cohesive limited palette drawn from image 1. Simplify for perfect readability at tiny sizes. Each icon is a fully separate object with a clear silhouette. No scenic background, tile, platform, shadow outside the object, backdrop, text, app icon frame, checkerboard, logos or other objects.
```

</details>
