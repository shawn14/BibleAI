# BibleAI 2.1.0 (13) release QA

CI run 51700551318
Native input df59ab0f40d85ebc0749f2566938fcb1d5ecb7c8bf056ebe49c47082f29bb951
Source 2cea46c8a9c5ea78f1dc239d7bb1811cc27c3296

An independent reviewer rejected 77b8fde and 13a532a, then accepted this source. The accepting report follows.

## BibleAI 2.1.0 (13), PR 13 at 2cea46c: ACCEPT

- **Commit:** `2cea46c8a9c5ea78f1dc239d7bb1811cc27c3296`, diff `13a532a..2cea46c`. The repo was not edited.
- **CI run:** 51700551318, https://github.com/shawn14/BibleAI/actions/runs/51700551318 on 2cea46c, attempt 1: **success**.
- **Native input digest:** `df59ab0f40d85ebc0749f2566938fcb1d5ecb7c8bf056ebe49c47082f29bb951`
- **Scripture.db SHA-256:** `ade850294d552a29cf3af8403e9e955983cae2fe64b8feb7290b7aa4cb35788a`

I found no defect that blocks release. This accepts the simulator-tested source for this digest only. It does not cover the signed build or the device checks under "Unproven". Any change to the app, UI tests, project, Pods or workflows changes the digest and needs a new run.

### Scripture
- All seven sources in `/tmp/src` are at their pinned commits with no local changes. My rebuild to a temporary path is byte-identical to the committed database, and SQLite's integrity check passes.
- Compared with 13a532a, exactly six KJV verses changed, and only in capitals:

| Verse | Now reads |
|---|---|
| 1 Chronicles 9:20 | "the LORD was with him" |
| 1 Chronicles 9:23 | "the house of the LORD" |
| Psalm 7:1 | "O LORD my God" |
| Psalm 68:20 | "unto GOD the Lord" |
| Psalm 106:48 | "Blessed be the LORD God" |
| Isaiah 3:15 | "saith the Lord GOD of hosts" |

- Psalm 68:20 is a correct addition; the Bible-kjv copy also has "GOD the Lord".
- WEB, BSB, original-language words, cross-references and dictionary entries are unchanged.
- The builder checks that each wrong phrase occurs once and that the corrected phrase is in Bible-kjv.
- The core job passed, including the WEB and BSB verse-gap checks and the KJV corrections check.

### CI
The core job and all five journeys passed, one test each with no failures or skips. Reader, Apple sign-in and sharing ran on iPhone 17 Pro (iOS 26.2). Today and Discover ran on iPhone SE 3 (iOS 18.6).

The two journeys that failed at 13a532a now finish:
- **Today:** the saved WEB note, Day 2 and the saved Gospel study all appear in screenshots.
- **Reader:** Apple's alert was cancelled, and the final settings and saved-note checks ran.

**Are the test changes hiding an app problem?** I don't think so.
- **Dropped letters:** the 61bc9c6 log reads "My WEBeading", so characters were lost while typing. The note editor is unchanged since before this release and is a plain text field. In this run each note was typed once, so the retry was not needed. A simulator cause is likely but not proven; type a note on a real iPhone.
- **Share sheet:** the wait for Copy went from 10 to 40 seconds. The run on fbfbdbe failed at that wait. The sheet appeared this time.
- **Apple's alert:** cancelling it is what a person would do. The check that restore never claims Premium is still there.

### Screenshots
I viewed all 75 on the `qa-evidence/2cea46c-*` branches, as side-by-side sheets about 750 to 900 px high: 37 reader, 17 Apple sign-in, 8 Discover, 8 sharing, 5 Today.
- **Paywall checklist:** seen on two journeys. Premium lists unlimited written studies. Free lists the offline Bible, Greek and Hebrew words, five written studies a day on supported devices, and plans and notes. Nothing is cut off.
- **Discover in context:** Matthew 11:28 (BSB) opens centred, with "Return to my reading".
- **Notes:** "My WEB reading" is complete in the editor and in Saved.
- **Prices:** unchanged at $49.99/year with a 7-day trial, and $6.99/month.
- I saw no overlap, dead end or unreadable text in the app.

### Known defects, none blocking

| Severity | File and line | Defect |
|---|---|---|
| Medium | `BibleAI/Resources/Scripture.db`; `BibleAI/Views/Reader/VerseSourcesView.swift` | The Berean source calls itself "Berean Study Bible" in its 66 book headers; the app says "Standard". 13 verses differ in wording from a copy labelled Standard. Confirm the edition. |
| Low | `BibleAI/Services/DailyReminder.swift:41, 78` | Reminders stop after 30 days without opening the app. |
| Low | `BibleAI/Services/StreakStore.swift:42, 48` | The five-verse count resets on relaunch. |
| Low | `BibleAI/Views/DiscoverView.swift:43` | Tapping through topics can earn a streak day. |
| Low | `BibleAI/Views/Reader/ScriptureReaderView.swift:193-203` | A swipe within about 0.35 seconds of opening a verse could be pulled back. From code reading, not reproduced. |
| Low | `BibleAI/Views/Reader/VerseSourcesView.swift:27, 88, 91` | CC BY licences are named but not linked. |
| Low | `BibleAI/Views/Reader/ScriptureReaderView.swift`; `BibleAI/Views/DiscoverView.swift:118` | The translation name is very pale grey. |
| Low | `.github/workflows/bible-release.yml` | The iCloud merge test (`sync_logic_test`) is not in CI. |

### Unproven
- Upgrading a real 2.0.4 install
- Two-device iCloud sync, including BSB verses
- Typing a note on a real iPhone
- Reminder delivery
- Apple Intelligence output
- Purchase and restore
- iPad, dark mode, largest text sizes, and long verses on Discover
- The Text and Sources screen and the error screen (no screenshots)
- Opening the nearest verse for a synced place this translation lacks (code reading only)
- KJV punctuation against other copies
- The signed build and the 2.1.0 release steps (read, not run)

