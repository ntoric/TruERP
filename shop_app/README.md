# TruERP Shop (buyer app)

Android app for **buyers** of a TruERP B2B shop: business owners who order
wholesale from the stores a super admin has put in the app. It lists the supplier's catalogue,
places orders, and tracks them with their full history. The seller manages
the orders in the TruERP web app as usual (B2B shop → Orders).

This is separate from `mobile/` (the seller's TruERP app). Buyers don't have
TruERP logins, so this app uses only the public storefront API,
`/api/v1/shop/:slug` (`backend/controllers/b2b_shop_public.go`). It needs
no backend changes.

## Which stores the app shows

Buyers don't enter a shop link. A super admin picks the stores in the
TruERP backoffice under **Shop App** (`/shop-app`):

- **Enable the shop app.** When it's off, the app shows the super admin's
  message instead of a store.
- **Stores in the app.** The stores to offer, in order, and which one opens
  first. A store appears only if it's active and its B2B shop is switched on
  (B2B Shop Manager).
- **Allow switching between stores.** When this is on and more than one
  store is live, buyers get a store switcher in the shop header, on the
  Account screen, in the Orders filter and in Track order. When it's off,
  the app opens only the default store and shows no switcher.

The app reads `GET /api/v1/shop-app/config` at launch, on
pull-to-refresh and when it returns to the foreground. It caches the last
response so it still opens offline.

## What a buyer can do

- **Browse:** search, category chips, sort, infinite grid, featured and
  discount badges, stock, minimum order quantity, and product detail with a
  gallery, quick bulk quantities and related products.
- **Cart:** kept per shop. Enforces minimum quantity, stock caps and the shop's
  minimum order value. Prices refresh from the live catalogue.
- **Checkout:** "Ordering for" a saved business. Returning buyers find their
  account and confirm it with the registered phone. New buyers add their
  business (GSTIN optional; picking a GSTIN fills in the state). Options to
  deliver to the address on file or a different one, plus a contact person,
  notes and the seller's terms.
  If the server reports a stale cart (409), the cart is rechecked and the
  affected lines are highlighted.
- **Orders:** history across shops with Active / Delivered / Cancelled
  filters, a status timeline with seller notes, an invoiced flag, "Order
  these again", contacting the seller (call / WhatsApp / email) and sharing.
  Orders placed on the website or by phone can be added with the order
  number and phone.

## How order history works

The public API has no buyer accounts. An order can be read only with its
number and the phone it was placed with. So the app keeps each order's
number and phone on the device and refreshes its status from
`GET /shop/:slug/orders/:number?phone=`. It refreshes when the Orders tab
opens, on pull-to-refresh, when an order is opened, and when the app returns
to the foreground. Open orders only, at most 10 per refresh, and none that
were checked in the last 2 minutes: the endpoint allows 20 lookups a minute
per IP. Status changes show as a badge on the Orders tab.

The cart, saved businesses and history live in SharedPreferences on the
phone, like the web storefront's localStorage.

## Run

```sh
flutter pub get
flutter run                                   # production backend
flutter run --dart-define=API_URL=http://10.0.2.2:8088/api/v1   # local backend from the emulator
```

The backend URL is fixed at build time with `--dart-define=API_URL=…`
(default `https://backend.truerp.co.in/api/v1`). The app has no setting to
change it and doesn't show it. Debug builds allow plain HTTP for local
backends; release builds don't.

## Test

```sh
flutter test
```

`test/fake_shop.dart` is an in-memory storefront that follows the backend's
rules (minimum quantity, stock, minimum order value, phone verification,
409s). The tests run against it and never hit a real server.

## Build

```sh
make signing-key   # once: creates the release key
make apk           # builds the APK and checks it carries that key
```

`make signing-key` creates `~/.truerp/truerp-shop-release.jks` and writes its
location and password to `android/key.properties` (not in git). To use a key
you already have: `make signing-key KEYSTORE=/path/to/key.jks`. Back up both
files: without them the installed app can never be updated. The command never
replaces an existing key. `make signing-info` shows the current one.

## App updates

A super admin adds releases in the backoffice under **Shop App → App
versions**: the version, the `https://` link of the APK (hosted on a CDN) and
optional notes. The app reads `GET /shop-app/version` at launch, on return to
the foreground and every 6 hours while open. It offers the newest published
version only if it's newer than its own and the link answers; otherwise it
stays silent and tries again after 10 minutes.

To release: `make bump` (raises the version and build number in
`pubspec.yaml`; `PART=minor`, `PART=major` or `VERSION=1.5.0` to choose),
`make apk`, upload the APK under a new file name, then add the version with
the link. Sign every release with the same key: Android
refuses an update signed with a different one, and the app won't offer it.
