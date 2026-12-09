# Tata project instructions

Build Tata as a portrait iPhone painting community with native SwiftUI navigation, AVFoundation playback and a finger-operated, layered drawing surface. Use English for source, documentation, accessibility labels and app-owned copy. Communicate with the owner in Chinese.

## Product and design

The external Gesso design package supplies the 21 approved artboards, typography, color tokens, artwork, portraits and raster controls. Preserve the original package. Tata is the display name, target, scheme and gallery wordmark. Use the custom Tata AppIcon. Build every screen from native elements. Keep screenshots and original brand composites outside the application bundle.

Show the Tata welcome cover on cold launch. Its button always opens the login page. A returning artist sees the saved email, Continue and Sign in with another account. Open the workspace only after the artist taps Continue with a valid session or completes email authentication. All five tabs require an authenticated, non-anonymous account. Keep the five destinations in Films, Gallery, Studio, Inbox and Profile order. Let the system draw status and home indicators and resize conversations for the keyboard. Keep the current artwork ID, draft ID and conversation ID across navigation.

## Storage and services

Require both artists to follow each other before sending a direct message, including an artwork attachment or a retry. Enforce this when the database inserts the message. After an unfollow, participants retain access to their existing conversation, subject to blocking and moderation. Signed-in artists can participate in Sketch circle independently of follow relationships.

Save editable marks, layer order and visibility, the active tool and a rendered preview together. Write each document atomically before publishing its new state to observers. Preserve private drawings, imported films, profiles and unsent messages. Keep starter artwork and archived correspondence distinct from live service outcomes. Require an explicit server acknowledgement to mark a message sent or delivered or an artwork published.

Use the Tata Supabase project for authentication and community data. Keep privileged keys on the server. Scope private data to the authenticated user and preserve legacy on-device libraries when switching accounts. Keep in-app purchases outside this backend. Wallet uses StoreKit 1 and the seven owner-supplied Diamond consumables in `Tata/Profile/WalletCatalog.swift`. Match their quantities and US reference prices in `Configuration/TataDiamonds.storekit`. Show the offers in a single-column list with localized StoreKit prices at checkout. Verify the signed receipt and commit credit to the purchasing account’s on-device ledger before finishing a purchase. Isolate Xcode, sandbox and production credits.

## Project and verification

Tata.xcodeproj and its shared Tata scheme are the project configuration. The target supports iPhone on iOS 17 or later. Confirm the distribution identifier and development team with the owner before distribution. Read the active global, project and target-directory rules before work and again before any authorized build or test.

Source parsing, resource inspection, plist checks and Xcode metadata inspection are permitted. Compilation, type checking, app or Simulator launch, Preview and runtime tests require the owner's explicit authorization. For authorized simulator work use the iPhone named Tata QA, preferring iPhone 15 for the 393 × 852 pt reference. Resolve its UDID by name at execution time.
