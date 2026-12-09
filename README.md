# Tata

Tata is a native iPhone painting community built in SwiftUI for iOS 17 and later. Open `Tata.xcodeproj` and select the shared `Tata` scheme. The display name, product, target and scheme are Tata. The development bundle identifier is `app.tata.studio`. The signing team is unset.

## Codemagic distribution

Select **Tata iOS App Store** in Codemagic to archive the shared scheme with Xcode 26.5 and upload the signed IPA to App Store Connect. The workflow uses the **Tata** integration, looks up the build number for Apple ID `6844933536`, and requires an App Store distribution certificate and provisioning profile for `app.tata.studio` in Codemagic. After Apple processes the upload, the build appears in TestFlight for manual review submission. **Tata signing validation** builds the signed IPA locally on the CI machine and skips the upload.

## Screen map

Each number identifies a PNG in the Gesso design package and its same-named SVG artboard. The reference frame is 393 × 852 pt. Interactive controls, navigation, text, media, canvas and sheets are native views.

The welcome and account screens precede the 21 artboards. Cold launch shows the Studio light artwork, the Tata wordmark and a single Welcome to Tata button. This button opens the login page. Returning artists see their saved email, a Continue button and a Sign in with another account link. Continue resumes the saved session and opens Gallery. Switching accounts signs out on this device and opens the empty email and password form. Signed-out visitors see that form immediately. The email form includes a Sign up link below the Sign in button. Switching forms keeps the email and consent choice and clears the password. Both forms require agreement to the current terms and privacy policy. A new email can start the same registration flow from either form. After tapping OK, the visitor can edit the original password and must enter it again. Successful registration signs the artist in and opens Gallery.

| Artboard | Screen | Entry in Tata |
| --- | --- | --- |
| 01 Films | Process films | Swipe to browse. Search by title, caption, artist or handle. Tap an artist to see their works and films. Tap the heart to like or unlike. The plus button imports a private movie. Publish a supported MP4 from its action rail. Shared movies download from Storage and play in AVPlayer. |
| 02 Gallery | Featured artwork and community grid | Gallery tab. Select a category, open the featured work or tap a grid tile. |
| 03 Studio | Drawing in progress | Studio tab or Open in Studio on an existing draft. The canvas fits the space above the tools, with Save draft and Continue above the tab bar. |
| 04 Inbox | Direct conversations | Search by artist or message text. Swipe left on a conversation to pin or unpin it, mark it as read or unread, or delete it from the inbox. |
| 05 Profile | My portfolio | Profile tab. Tap anywhere on the Wallet row to open it. Switch between Works, Saved, Liked and Drafts in place. The gear opens Settings. Tap Followers or Following to browse artists. |
| 06 Artwork | Selected artwork | Open a Gallery, Discover, Saved or portfolio item. Scroll past the caption to read and reply to comments. The comment button jumps to the same section. Earlier artwork attachments open their stored artwork snapshot. |
| 07 Publish | Publication form | Studio → Continue. Edit the title, caption, category and medium. Offline saves retain the editable drawing. |
| 08 Conversation | Artist conversation | Read an existing conversation. Mutual followers can also start one from an artist profile or artwork and send text or a photo. The plus button opens local microphone and camera previews. |
| 09 Film comments | Comment sheet | Films → Comments. Published drawings show timestamped comments and replies inline, and films show them in a sheet. Comments on private imports stay on the device. |
| 10 Brushes | Brush library | Studio → current brush or brush icon. Apply the brush and pixel width. |
| 11 Saved | Saved works and films | Profile → Saved shows the collection below the profile tabs. Tap an artwork for its details or a film for playback. |
| 12 Drafts | Editable drawings | Profile → Drafts shows the draft list below the profile tabs. Select a drawing to resume it in Studio or choose New canvas. |
| 13 Discover | Search and categories | Gallery → Search or View all. Search titles, media, artist names and handles. |
| 14 New canvas | Format and paper setup | Studio → plus or Drafts → New canvas. |
| 15 Palette | Color palette | Studio → color swatches. Select a color and tap Use color. |
| 16 Layers | Layer selection and visibility | Studio → Layers. Add or select a layer, move it up or down, toggle visibility, adjust opacity or use Multiply. |
| 17 New message | Mutual follows | Inbox → compose. Search mutual followers by name or username. |
| 18 Edit profile | Portrait and profile fields | Profile → edit. The system photo picker supplies the portrait. |
| 19 Blank canvas | Empty drawing surface | New canvas → Create canvas. Touch or drag directly on the paper to paint. |
| 20 Published artwork | Confirmed publication | Opens after the service returns a matching publication receipt and local persistence succeeds. The same work appears in My portfolio. |
| 21 Sketch circle | Group conversation | Inbox → New message → Sketch circle. Tap a shared sketch to view it. |

### Login agreements

The checkbox above Continue or Sign in starts unchecked. Beside it, a single sentence contains separate links to the two documents and wraps with the available width and text size. Each agreement opens in an offline PDF reader and Done returns to the same form. Registration uses the choice made on the sign-in form. Switching accounts or starting a new entry resets the checkbox. After authentication, Tata writes the first acceptance of each document revision to the account's local AgreementReceipts directory before opening Gallery.

All iPhone and simulator builds use the December 8, 2026 English edition. The [Terms of Service](https://yuygizkrzsbuzcctogob.supabase.co/storage/v1/object/public/tata-legal/2026-12-08/TermsOfService.pdf) and [Privacy Policy](https://yuygizkrzsbuzcctogob.supabase.co/storage/v1/object/public/tata-legal/2026-12-08/PrivacyPolicy.pdf) are publicly readable before sign-in. The app bundles identical copies for offline reading. Agreement receipts bind the account to both PDF contents and versioned URLs. The editable English sources and reproducible release generator are in [Documentation/Agreements](Documentation/Agreements).

## Drawing and local data

The drawing surface accepts individual taps and continuous strokes. It stores normalized points, brush family, color, pixel width and eraser marks in ordered layers. Erasing affects the active layer. Undo and redo cover strokes and layer edits, including changes to stacking order, during the current editing session. The live canvas and saved previews composite layers with the same opacity and blend rules. Studio preserves the canvas ratio across iPhone sizes. Full-resolution export uses a 1600-pixel width and the selected aspect ratio.

Creating a canvas saves the blank draft and its paper preview before switching the editor to it. Save draft writes editable layers, brush and eraser selection, and a JPEG preview under `Application Support/Tata/Accounts/<account ID>/Drawings`. The file is replaced atomically before Profile or Studio receives the saved value. Studio also saves pending changes on tab switches and backgrounding. On reopening, the stored drawing ID restores the selected document. Studio → New canvas → Drawing templates offers Orchard pear and Harbor sail for free, Tulip pitcher for 80 Diamonds and Glasshouse for 160 Diamonds. Selecting a paid template opens a price confirmation or shows the shortfall and a link to Wallet. Confirming the price immediately records the debit and entitlement together in the current account’s local wallet for the verified StoreKit environment. Canvas setup shows the amount spent and the remaining balance. Creating a drawing uses the existing unlock. Later uses create independent drafts. The picker previews and the editable canvas use the same original stroke layers. Each copy has a fresh drawing ID, a blank active layer, and the chosen format and paper. The supplied Poppy and Hand studies begin with raster art from the design package. New marks remain editable as strokes.

The local library stores the profile, likes, collections, comments, imported film metadata, messages and acknowledged publications. Imported videos are private copies in Application Support/Tata/Films. The composer saves text and attachments to the signed-in account’s private per-conversation draft as the artist edits. The chat photo picker prepares a JPEG up to 900 pixels on its longest edge. Send saves it to the existing account outbox and submits it with the message. Tapping a photo opens it full screen. Earlier artwork messages retain their detail view. The voice and video screens use local device controls. The video screen opens with the camera off. Close preview returns to the conversation. The switch-camera and speaker buttons sit on the left, mirroring the microphone and camera buttons on the right. Tapping the camera requests access on first use. The switch-camera button stays visible and becomes available during capture when an alternate camera is present. Enabling the microphone displays its input level. Closing the screen or backgrounding the app releases capture. These screens do not invite a peer or transmit audio or video. Direct message read receipts compare the peer’s read position with the server timestamp of the message. The starter portfolio, artist credits and archived conversations come from the handoff. Profile counts use the portfolio and acknowledged follow relationships.

Pinned conversations appear first. Within each group, the most recent message comes first. Mark as unread adds a personal reminder that clears when the conversation opens. Mark as read also advances the server read position when messages are unread. Deleting a conversation removes its row from this account’s inbox on this iPhone. A newer message brings it back. Message history and unsent drafts remain available.

## Media and service configuration

The shared community catalog supplies playable films independently of the handoff. The design package supplies ten artwork images and four portraits. Cobalt coast has a poster. A matching licensed movie can be added as `cobalt-coast.mp4` in the target's Copy Bundle Resources. Files import supports private process videos. The app validates a video track, playability and finite duration, extracts its cover and uses AVPlayer for playback. Time, seeking and playback controls depend on player-item readiness. One player belongs to the visible film. Each video and its poster fill the page from the top of the screen to the tab bar. The header controls sit below the status bar. Above the playback controls, the artist, title and caption sit at the lower left and the action buttons sit at the lower right. The title wraps to two lines and the caption to three. The Comments button opens the discussion. While the selected film loads, its poster covers the whole page. Opening comments pauses it and preserves its position.

Tata connects to the hosted Supabase project in Thingtill Org. The client uses the project's publishable key. Email and password authentication unlocks account profiles, saved works, likes, shared artwork and film discussions, publication, direct messages and Sketch circle. The Supabase Swift SDK manages authentication. The native service reads authorized PostgREST and Storage endpoints and submits publication and message requests to the Tata Edge Function.

Each signed-in account has a separate device library. Data from earlier guest-enabled versions stays in its original local library. Artists confirm publication in Studio. Editable layers and private imported films stay on the device.

The deployed schema, function, client configuration and verification record are described in [Supabase integration](Documentation/Supabase.md).

## Design sources and verification

The source handoff and original generation records are in the [Gesso design package](../UI%E8%AE%BE%E8%AE%A1%E5%9B%BE/Gesso/). The project includes its own copies of the production art and navigation glyphs. See `Documentation/Assets.csv` for asset paths, origin and file hashes. The launcher and the responsive gallery wordmark are specific to Tata. See `Documentation/Brand.md` for the launcher artwork source.

Static inspection covered the project, scheme, resources, identifiers, brand strings and image dimensions. On December 8, 2026, the Supabase-connected Debug scheme built, installed and launched on Tata QA with Xcode 26.3. Gallery opened with the Tata wordmark. Simulator interaction covered account, messaging and publication entry points. See the [verification record](Documentation/Supabase.md#verification) for the scope of authenticated and public service checks.

## Community and wallet

The [Social Life contact sheet](CommunityMedia/SocialLife/ContactSheet.jpg) previews five photographs and four short films about everyday social life. The [media folder](CommunityMedia/SocialLife) contains the JPEGs and portrait MP4s. Source links, creator credits and publication IDs are in the [community register](Documentation/Community/collection.json).

An artist’s public profile counts visible drawings and films together. Both appear in one grid ordered by publication date. A film card opens the selected film in Films. The profile refreshes its catalog and follow lists when opened or pulled down.

Published films, artworks, follows, blocks and reports use the same account and publication routes for every artist. The [community media register](Documentation/Community/collection.json) credits the original artists and filmmakers, sources, licenses and downloaded file hashes. A publication's account is its publisher. Credits remain in the caption.

The portfolio shows published films and private imports under Works. Saved and Liked display the current artist’s marked artwork and films under the same profile header. Opening an artwork and returning restores the selected collection. Followers and Following open artist lists that respect account visibility.

Profile → Wallet opens the Diamond balance, a single-column list of seven packs, a fixed Buy button and Recent activity. Tap anywhere across an available pack's row to select it. The catalog in `Tata/Profile/WalletCatalog.swift` records the owner's product identifiers, quantities and US reference prices. Only offers returned by StoreKit can be selected. The confirmation and native payment use the storefront price. Pull down or tap Refresh to reload prices and retry an unfinished delivery.

StoreKit 1 observes the payment queue from launch. Before submission, the wallet saves a unique payment UUID and product in the signed-in account's ledger. If an interrupted purchase returns without its UUID, the wallet looks up the exact transaction ID in StoreKit's verified unfinished transactions and recovers its signed account token. Delivery requires a matching account ledger entry and a valid signed app receipt for the bundle, environment, transaction ID, product and quantity. Canceled purchases are ineligible. Legacy receipts can omit the product type. Their exact product ID must still belong to the consumable catalog. The wallet commits the purchase history and credit together in `Application Support/Tata/Accounts/<account ID>/DiamondWallet.json` before finishing the transaction. Replayed deliveries credit the transaction once. Xcode, Apple sandbox and production have separate totals. Balances and history are local to this iPhone.

Running the shared Tata Debug scheme in Xcode starts a local StoreKit session with `Configuration/TataDiamonds.storekit`. To use Apple's catalog, select None under Run → Options → StoreKit Configuration. The fixture is also included in the UI-test bundle for isolated SKTestSession runs. Debug supports local test receipts, and Release accepts Apple receipts. Purchase registration and availability in App Store Connect need separate verification.

Shared films can be refreshed, shared and browsed continuously. Private imports stay local until the owner publishes an MP4 (up to 50 MB). Direct chat tracks per-participant read positions. Sketch circle includes all community accounts visible to the viewer. The Settings gear in Profile opens the list of blocked artists, the Terms of Service and the Privacy Policy. Its Account section includes sign-out and password-confirmed account deletion.

The shared scheme includes iPhone UI tests for agreement reading and consent on both login paths, artist discovery by handle, follower navigation, portfolio film playback, the seven Diamond pack rows, blank and edited draft recovery, and live layer compositing. The login test reads TATA_QA_EMAIL and TATA_QA_PASSWORD from the test runner's environment. Never put account credentials in the scheme. The opt-in `testLocalDiamondPackDelivery` uses the shared scheme’s Xcode fixture and operates the native purchase sheet to check fixture prices, app and system cancellation, credit for all seven packs and balance after relaunch. For a new isolated bundle ID, run its Tata scheme in Xcode on Tata QA with `TataDiamonds.storekit` selected before starting the UI test. The native sheet uses that installation’s local catalog. Set `TATA_QA_LOCAL_WALLET=1` for the isolated test account and container.

### Local wallet verification

On December 8, 2026, the shared Tata Debug scheme loaded the seven consumables on Tata QA (iPhone 15, iOS 26.3.1). Dismissing the native Xcode payment sheet for the $0.99 pack kept the balance at zero and re-enabled Buy.

An isolated installation built from the same source completed each of the seven purchases through the native Xcode payment sheet. Each sheet showed the expected US price and Diamond quantity. The wallet recorded seven distinct Xcode transactions totaling 112,700 Diamonds, with no outstanding purchase intents. Recent activity showed all seven amounts. A cold launch restored the full balance.

The separate unattended UI test stopped before checkout because StoreKit Test returned `SKInternalErrorDomain Code=3` and did not enable dialog suppression. Apple sandbox and production purchases were outside this verification.

### Studio and community regression checks

On December 9, 2026, two targeted UI tests ran on Tata QA (iPhone 15, iOS 26.3.1). The template gallery showed both free and both paid studies. A landscape Orchard pear draft restored its ID, drawn pixels and three layers after relaunch. A fresh isolated installation opened Wallet from the insufficient-balance prompt and received 400 test Diamonds through local Xcode StoreKit. Tapping the Tulip pitcher card opened the 80-Diamond confirmation immediately. Canceling kept the card locked. Confirming and leaving canvas setup before creating a drawing left 320 Diamonds in Wallet. Unlocking Glasshouse and reusing Tulip pitcher after relaunch left 160 Diamonds. Its ledger had exactly two template debits (80 and 160) and three distinct editable drafts with previews. This run covered the local Xcode payment environment. The regular simulator installation was updated. Its free-template UI run stopped at an unfocused email field during sign-in. The same free-template and draft recovery test passed in the signed-in isolated installation.

On December 9, 2026, a Debug UI test on Tata QA (iPhone 15, iOS 26.3.1) opened *Lunch in the long grass*, scrolled from the post into its full discussion, used the comment shortcut and entered a reply to Quinn Lane. The test canceled the reply and returned to search without posting.

On December 9, 2026, a Debug UI test on Tata QA (iPhone 15, iOS 26.3.1) used two temporary local conversations to verify the three trailing swipe actions. It checked ordering after pinning and unpinning, clearing the unread reminder when opening a chat, and persistence of the pin, reminder and inbox deletion across launches. It did not send messages between accounts.

On December 8, 2026, a Debug UI test on Tata QA (iPhone 15, iOS 26.3.1) opened all three chat actions, returned to the same conversation after both local call screens, selected a QA image from the system Photos picker, and removed it from the composer. Send became available only while the photo was attached. The test ended before submission. It also verified the absence of a connection label on both call screens, the order and mirrored spacing of the five video controls, the disabled switch-camera button with the camera off, the first-use system camera permission prompt and the no-camera message after granting access on the simulator. Physical camera and microphone capture were outside this run.

On December 8, 2026, four Release UI tests passed across two runs on Tata QA (iPhone 15, iOS 26.3.1). A newly created blank landscape canvas survived a cold launch. Changing the painted layer to zero opacity restored the original paper pixels on screen. One undo restored the painted pixels. After reordering layers, selecting the eraser, saving and relaunching, the canvas and active tool matched the saved state. Inspection of the new QA draft confirmed two editable layers, a stroke, the selected eraser and a 704 × 528 JPEG preview containing the stroke.

The community tests opened Red Collar through an artist handle search, opened an artist from the Following list, played a published film from the QA account's portfolio, and exercised the existing playback, wallet, Sketch circle member list and consent flows. Two-account message delivery, moderation writes, public posting and Apple transactions were outside these runs.

A separate Release UI test on Tata QA opened Settings and Blocked artists, selected Saved and Liked in place, opened a marked artwork from each collection and returned to the selected chip without an alert. It also switched back to Works. The test passed without changing the account’s marks.

The inline Drafts test on Tata QA opened and dismissed New canvas from Profile, opened an existing draft and matched its ID to the drawing in Studio. Returning to Profile kept Drafts selected, and switching to Saved replaced the draft list. No draft was created or edited during this test.

A Release layout test on Tata QA reproduced a 41 pt overlap between Save draft and the tab bar. After the fix, both Studio actions were fully visible with a 12.7 pt gap above the tab buttons. The test saved Poppy study locally, opened the publication form and returned to Studio.
