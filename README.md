# ProductFinder

**Find the best products, not the sponsored ones.** ProductFinder is a free macOS menu bar app. Click the bag icon next to the battery, describe what you want in English or Romanian, and it searches online shops at once: big stores and the small shops a normal web search finds. It then shows you the products that really match your description, ranked by honest ratings, with every ad and sponsored listing removed.

- 🌐 **Every shop:** eMAG, CEL.ro, Auchan, Carrefour, Dedeman, Noriel, ITGalaxy and Amazon, plus any online shop that a web search turns up (WooCommerce, Shopify, PrestaShop, Magento and custom stores are read automatically). Specialist shops are asked only about what they sell (Noriel about toys and toy brands like LEGO, Dedeman about tools and garden, ITGalaxy about electronics and brands like Sony or Asus).
- 🚫 **No ads:** sponsored, promoted and ad placements are detected and thrown away. Only organic web results are used.
- ⭐ **Real reviews:** 4.8★ from 3,000 reviews beats 5.0★ from 2 reviews. Ratings are calibrated per store.
- 🎯 **Matches your words:** "casti wireless noise cancelling sub 500 lei", "cafea boabe arabica" and "insulated travel mug 500ml" all work, including budgets ("under 300 eur", "sub 500 lei"), exclusions ("without subscription", "fara sac") and model numbers ("sony wh-1000xm5"). The exact model you name is the one you get: "iphone 15 case" never shows iPhone 15 Pro or Plus cases, "galaxy s24" never shows the S24 Ultra or FE, "pixel 8" never shows the Pixel 8a, "macbook air" never shows a MacBook Pro, and "airpods pro 2" never shows some other brand's "Buds Pro 2".
- 💶 **Real lei:** prices in euro, dollars or pounds are converted at the National Bank of Romania's rate of the day (shown as "≈ 2.240 lei").
- 🏷️ **Compare prices:** the same product sold by several shops is one card with every shop's price. "Cheaper at kfea.ro: 102,99 lei" appears right on the card, and "eMAG +4" opens the full price list, cheapest first. Colours of one model (WH-1000XM5**B**, …XM5**S**), the same barcode, or the same brand and model code count as the same product; 128 GB and 256 GB, a 6-pack or a case do not.
- 🔗 **Find it cheaper:** paste a product link from any shop (eMAG, Amazon, Carrefour, a small web shop…) and ProductFinder reads that product, searches it everywhere and tells you who sells it for less: "Your link: eMAG · 119,99 lei → Cheaper at magazincafea.ro: 100,90 lei (−19 lei)". Copied a link? The panel offers "Link copied · Find it cheaper" (it only reads the clipboard when you click).
- 📋 **All results at once:** switch from the card to a list of every match (up to 60), sort by best match, price, **price per kg / litre** or rating, and filter by shop, Romanian shops only, price range or rated products.
- 🔒 **Private and free:** no account, no API keys, no LLM download. Optional on-device Apple Intelligence (macOS 26) helps with long, chatty descriptions; nothing leaves your Mac except the shop searches themselves.
- 🪶 **Light:** about 70 MB of RAM, runs fine on an 8 GB MacBook Air.

## Install

You need a Mac with **macOS 14 (Sonoma) or newer**, Apple Silicon or Intel.

### Option A: one line, no developer tools (recommended)

Open **Terminal** (press ⌘ Space, type `Terminal`, press Return), paste this, and press Return:

```bash
curl -fsSL https://raw.githubusercontent.com/alexncrsc/ProductFinder/main/scripts/get.sh | bash
```

It downloads the latest release, puts **ProductFinder** in your Applications folder and opens it. That's it.

### Option B: build it yourself from the source

```bash
git clone https://github.com/alexncrsc/ProductFinder.git
cd ProductFinder
./install.sh
```

If Apple's free **Command Line Tools** aren't installed yet, a system window will ask to install them. Click **Install**, wait for it to finish, then run `./install.sh` again. The first build takes 2–4 minutes.

### Option C: download manually

1. Download `ProductFinder.zip` from the [latest release](https://github.com/alexncrsc/ProductFinder/releases/latest) and double-click it.
2. Drag **ProductFinder.app** into **Applications**.
3. The app isn't notarized by Apple, so the first time **right-click it → Open → Open**. You only need to do this once.

## Starts with your Mac

ProductFinder turns on **Open at login** the first time it runs, so it's always in the menu bar after you restart. To change that, open the panel → settings (the sliders icon, or ⌘,) → **Open at login**. You can also manage it in **System Settings → General → Login Items**.

## How to use

1. Click the **bag icon** in the menu bar.
2. Type what you want, the way you'd say it, and press **Return**:
   - `noise cancelling headphones under 500 lei`
   - `tastatura mecanica tkl`
   - `cafea boabe arabica`
   - `smartwatch without subscription`
   - `quiet coffee machine for the office, not expensive`
3. Browse the results with **← / →**, the arrows, or the thumbnails. **Return** opens the product in the shop; the 🔗 button copies the link.
4. To see everything, click the **list** icon above the results: ↑ / ↓ to move, click a row to see its card, ⌘-click to open the shop. **Sort** and **Filter** sit next to it.
5. To check a price you saw somewhere, **paste the product's link** into the search field and press Return.

The first results appear in about a second. More arrive as each shop answers, including the shops found on the web; the product you are looking at stays put while the list fills in.

**Status chips** show what happened with each source: ✓ worked, ⚠ the shop is temporarily limiting requests (the others still answer), ✗ failed. When many sources answered they are grouped into one "✓ N sources" chip; hover it to see each one. The 👁‍🗨 number is how many ads were removed.

**Settings:** choose which sources to search (grouped as Romania, International and the rest of the web), turn Apple Intelligence on or off, show 5–20 results, and toggle Open at login.

## How it picks "the best"

1. **Understands the description.** A built-in English/Romanian vocabulary finds the product type (headphones = căști), the features, the budget, the excluded words and any model codes. About 300 product types are known in both languages (ghiozdan = backpack, căciulă = beanie, drujbă = chainsaw…). Romanian diacritics, "5 l" vs "5l", spelling variants and misspelled brands ("carhart" → Carhartt, "samsumg" → Samsung) are handled. On macOS 26, Apple's on-device model also reads long conversational descriptions.
2. **Searches everywhere in parallel.** It queries the store sources and runs a normal web search (DuckDuckGo and Bing, organic results only). As soon as the first search engine answers it starts visiting the shops that came up, reading their products from schema.org data or from their product grid. If a shop's page isn't a listing for your search, it uses that shop's own search box. Each source has its own time limit, so a slow or broken site never blocks the others. Prices are read carefully: crossed-out old prices, instalments ("24 rate de la 240 lei/lună"), savings badges and per-kilo prices are not the price.
3. **Removes the noise:** ads and sponsored items, out-of-stock items, anything outside your budget, anything containing words you excluded, accessories ("case for…") when you asked for the device, products of a different type (empty filter bags when you asked for drip coffee bags), anything missing a brand or model you typed (a Carhartt beanie when you asked for a Carhartt backpack), other models of the same line (iPhone 15 Pro when you asked for iPhone 15), and shop category pages that pretend to be a product.
4. **Ranks:** 60% how well it matches (right product type plus the features you asked for) and 40% quality (a Bayesian rating average, so few reviews count less, plus popularity). The shops' own ordering, where paid placement lives, is ignored.
5. **Groups** the same product sold in several shops into one result with every shop's price, cheapest first, and points out when another shop is cheaper. Listings whose numbers differ (128 GB vs 256 GB, 1 kg vs 6 × 1 kg) or whose prices are far apart are kept apart.

## Command line (optional)

The same engine works in Terminal:

```bash
swift run pf "casti wireless noise cancelling sub 500 lei"   # ranked results with scores and reasons
swift run pf --raw --only Web "cafea boabe"                    # everything a source returned, ads marked
swift run pf --no-apple "..."                                  # without Apple Intelligence
swift run pf --timing "galaxy s24"                             # seconds to the first and to the complete results
swift run pf --cheaper "https://www.emag.ro/…/pd/…/"            # find the product of a link cheaper in other shops
```

## Tests

```bash
swift run pf-tests          # 1,232 offline checks: store parsers on saved real pages, the any-shop reader,
                            # query understanding (RO + EN), brand typos, exact models, exchange rates,
                            # prices (instalments, savings, old prices), ranking, ad removal, timeouts,
                            # blocked stores, results shown while shops are still answering, price comparison
                            # (colours, barcodes, sizes), sort and filter, price per kg, product pages and links
./scripts/usage_test.sh     # live usage tests: 160 real searches in Romanian and English (scripts/queries.txt).
                            # Every result must contain what was asked for (e.g. "carhartt" and a backpack word)
                            # and never what it must not ("iphone 15 case" → no "15 pro max"), plus no ads,
                            # working https links, budget, excluded words, no duplicates. Ends with a speed report.
./scripts/usage_test.sh --apple   # the same with Apple Intelligence on
```

(These run with only the Command Line Tools; Xcode isn't needed.)

## Uninstall

Quit it from the panel (Quit, or ⌘Q while the panel is open), then delete **ProductFinder** from Applications. To also remove its settings:

```bash
defaults delete io.github.productfinder.app
```

## Troubleshooting

- **"ProductFinder can't be opened because Apple cannot check it":** right-click the app → **Open** → **Open** (once). The one-line installer already does this for you.
- **A source shows ⚠:** that shop is briefly limiting automated requests (Amazon does this sometimes). The search still works with the others, and the source is retried after two minutes.
- **No icon in the menu bar:** on a MacBook with a notch, a full menu bar can hide icons behind the notch. Quit a few menu bar apps or use a menu bar manager.
- **Results look off for a shop:** shops redesign their sites. Please open an issue with your search text.

## Limitations

- Shops that load their products only with JavaScript, or that block automated visitors (for example Altex, PC Garage, Flanco, Decathlon, Notino, OLX, evoMAG, IKEA), can't be read directly. They may still appear through the web search. ProductFinder never tries to get around a shop that blocks it.
- ProductFinder makes one request per shop for each search you type, the way a browser would; it never crawls shops. Price-comparison and price-history sites (Pricy, xPrice, Istoric-Preturi, Skroutz…) are never read: their data is theirs.
- Shops that show a captcha are reported as "limiting requests" and skipped; ProductFinder never tries to solve or get around one.
- Ratings are only shown when a shop publishes them.
- "Find it cheaper" compares with the shops the search reaches. "No other shop found" means none of them listed that exact product (same model, size and colour group), not that nobody in the world sells it. Prices are read from the shops' pages at search time.

## Building a release (maintainers)

```bash
./scripts/build_app.sh --universal                 # Apple Silicon + Intel app in build/
ditto -c -k --keepParent build/ProductFinder.app ProductFinder.zip
gh release create v$(cat VERSION) ProductFinder.zip --title "ProductFinder $(cat VERSION)"
```

Project layout: `Sources/ProductFinderCore` (query understanding, store and web sources, ranking), `Sources/ProductFinder` (the SwiftUI menu bar app), `Sources/pf` (command line), `Tests/pf-tests` (tests and saved pages).
