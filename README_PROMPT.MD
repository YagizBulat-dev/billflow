# BillFlow — Flutter App Build Prompt (Free-Tier Stack)

Use this as the master prompt/spec for your AI coding agent. It covers product 
context, tech stack, architecture, design system, and page-by-page 
functionality so the agent can build the whole application coherently in one 
pass (or iteratively, feature by feature).

This version targets **Flutter**, built to run cross-platform from a single 
codebase (Web primarily, with Mobile/Desktop support built in for free since 
Flutter compiles to all of them). The entire stack is chosen to run on **free 
tiers**, appropriate for a demo/trial project with no budget.

---

## 1. Project Context

Build **BillFlow**, a bill and subscription management dashboard for 
individuals and small businesses, built with Flutter.

**Mission:** Help people take control of their financial obligations through 
an intuitive, modern interface — eliminating missed due dates and budget 
uncertainty, and giving users a sense of financial calm and control.

**Vision:** Become the go-to standard for financial tracking, evolving from a 
passive bill list into a proactive AI assistant that analyzes spending habits 
and suggests budget optimizations (e.g. "your grocery spend is up 20% this 
month" or "next month is payment-heavy, set money aside now").

**Core problems it solves:**
1. **Forgotten due dates** — people can't mentally track dozens of different 
   bill due dates, leading to late fees or service cutoffs.
2. **Silent subscription leaks** — recurring charges for unused services 
   (forgotten gym membership, unused magazine subscription) that quietly 
   drain money every month.
3. **Spreadsheet fatigue** — no lightweight, pleasant alternative to manual 
   Excel tracking or paper notes for people who want budget visibility 
   without the busywork.

**Product promise to the user:** "You're in control, you're not missing 
anything." Every screen should reinforce calm confidence, not financial 
anxiety.

---

## 2. Tech Stack (100% Free Tier)

- **Frontend framework:** **Flutter** (Dart) — build with `flutter create`, 
  target Web as the primary platform (`flutter build web`), keep Mobile 
  (Android/iOS) buildable from the same codebase since Flutter gives this for 
  free architecturally
- **State management:** **Riverpod** (free, open-source, recommended over 
  plain Provider for this size of app)
- **Charts:** **fl_chart** package (free, native Flutter charting — bar, 
  line, pie/donut charts for the dashboard, reports, and budget screens)
- **Backend & Database:** **Firebase** (free Spark plan)
  - **Cloud Firestore** — NoSQL database for bills, subscriptions, payments, 
    budgets, categories, insights
  - **Firebase Authentication** — email/password + Google sign-in, free
  - **Firebase Hosting** — free static hosting for the Flutter Web build
  - Free tier limits (as of writing) are generous enough for a demo project: 
    1GB stored data, 50K reads/20K writes per day on Firestore, unlimited 
    Auth users. The agent should verify current Firebase free-tier limits 
    since these can change.
- **AI features (assistant chat, insights, budget suggestions):** Use a 
  free-tier-friendly LLM API. Two options for the agent to choose from:
  - **Anthropic Claude API** — no permanent free tier, but new accounts get 
    free trial credits; fine for a demo/trial project as long as usage stays 
    within the trial credit
  - **Google Gemini API** — has an actual ongoing free tier (generous daily 
    request limits on Gemini Flash), which may be the safer choice for a 
    long-running $0 demo, and integrates naturally since it's also Google 
    (same ecosystem as Firebase)

  Build the AI service as an abstracted interface (e.g. an `AiService` class) 
  so the underlying provider (Claude vs Gemini) can be swapped without 
  touching UI code.
- **Local/offline support:** Firestore's built-in offline persistence 
  (free, no extra setup) so the app remains usable without constant 
  connectivity
- **Icons:** `lucide_icons` or Flutter's built-in Material icons (free)
- **Fonts:** `google_fonts` package — Inter or a similar geometric sans-serif, 
  free and bundled at build time

No paid services, no credit card required for any piece of this stack at 
demo scale.

---

## 3. UI/UX Philosophy

BillFlow is a **professional dashboard experience**, not a stripped-down 
mobile form. Even on Flutter (which is often used for simpler mobile apps), 
design this with desktop/web-first density and information richness in mind, 
adapting gracefully to smaller screens:

- **Left navigation rail/drawer = control center.** On wide screens 
  (web/tablet/desktop), use a persistent, collapsible `NavigationRail` or 
  custom sidebar with the BillFlow logo and full nav tree. On narrow screens 
  (phone), collapse this into a `Drawer` or bottom navigation.
- **Main content area = action & analysis space.** This is where the bulk of 
  the screen goes — adding bills, filtering data, reading charts, taking 
  actions.
- **Dark theme, modern and trustworthy.** Deep dark background tones with 
  vibrant accent colors (indigo, purple, green status indicators) — premium, 
  easy on the eyes, not garish. Implement as a Flutter `ThemeData.dark()` 
  extension using the color tokens below.
- **Calm, never alarming.** Even overdue/warning states use restrained color 
  intensity — the tone is "helpful nudge," never "red alert."
- **Responsive by construction:** use `LayoutBuilder`/`MediaQuery` breakpoints 
  so the same codebase adapts between phone, tablet, and web/desktop layouts 
  — this is one of Flutter's core strengths, use it fully.

---

## 4. Design System

```
COLOR PALETTE (dark theme):

Background layers:
- App background: #0B0E14 (near-black navy)
- Sidebar/nav background: #10141F
- Card/surface background: #151A25
- Card border: #232838 (1px, subtle)
- Elevated/hover surface: #1B2130

Accent colors:
- Primary accent (Indigo): #6366F1 — primary buttons, active nav state, 
  key CTAs, links
- Secondary accent (Purple): #A855F7 — secondary highlights, AI-related 
  features (chat, insights) to visually distinguish "smart" elements
- Success / positive (Green): #22C55E — paid status, positive trends, 
  savings
- Warning (Amber): #F59E0B — due soon, approaching budget limit
- Danger (soft Red): #F87171 — overdue, over budget — muted, not harsh
- Info (Cyan/Teal): #2DD4BF — neutral informational accents, secondary 
  chart series

Text:
- Primary text: #E4E7EC
- Secondary/muted text: #8B92A8
- Disabled text: #565D75

Status badges (pill-shaped, tinted background + colored text):
- Paid: bg rgba(34,197,94,0.12), text #22C55E
- Due soon: bg rgba(245,158,11,0.12), text #F59E0B
- Overdue: bg rgba(248,113,113,0.12), text #F87171
- AI/Smart tag: bg rgba(168,85,247,0.12), text #A855F7

Typography: Inter via google_fonts package
- Page titles: 24-28px, semibold, primary text
- Metric numbers: 32-40px, bold, primary text
- Section labels: 11-12px, uppercase, letter-spacing 0.05em, muted text
- Body: 14px regular

Shape & elevation:
- Card border radius: 16-20px (BorderRadius.circular)
- Button/input radius: 10-12px
- Cards use subtle border + slightly lighter surface color for depth 
  instead of heavy shadows (dark theme convention), plus an optional soft 
  indigo/purple glow (low opacity BoxShadow) on hover/focus for interactive 
  cards
- Charts (fl_chart): rounded bar tops, gradient fills fading from accent 
  color to transparent, smooth line charts with soft area gradients 
  underneath

Icons: outline style, rounded — lucide_icons package fits this well

Motion: subtle 150-200ms ease transitions on hover/active/tap states via 
Flutter's AnimatedContainer/AnimatedSwitcher; avoid anything flashy or slow
```

---

## 5. Information Architecture / Screens

Build the following screens as a cohesive app sharing the nav shell + design 
system above.

**OVERVIEW**
- Dashboard
- Bills
- Reports & Insights

**FINANCIAL MANAGEMENT**
- Subscriptions
- Payments
- Budget Planning

**SETTINGS**
- Accounts & Integrations
- Notifications
- Security

Plus a global **AI Assistant** entry point (nav promo card + dedicated full 
screen + optionally a slide-out/modal chat panel accessible from any screen).

### 5.1 Dashboard
The landing screen after login. Shows:
- 3 top metric cards: Total Obligations, Paid This Month, Upcoming Payments 
  (with trend indicators and a small visual per card — heatmap dots, mini 
  bar, category split bar)
- AI Insights section: 3 short proactive insights (spending trend, 
  delay/overdue risk, next-month forecast), each with a "view more" action, 
  plus an inline "ask anything about your finances" input that opens the AI 
  assistant with that context
- Payment calendar/trend chart (toggle Year/Quarter/Month) showing paid vs 
  upcoming amounts over time, built with fl_chart
- Budget usage summary card: % of monthly budget used, category breakdown 
  bars

### 5.2 Bills
Full list of all bills (one-time and recurring):
- Filters: All / Due Soon / Paid / Overdue, search, category filter
- Each row/card: biller icon, name, category tag, due date with status 
  badge, amount, quick actions (Pay, Edit, Delete)
- "+ Add Bill" flow: form with biller name, category, amount, due date, 
  recurrence (one-time/monthly/yearly), optional autopay toggle
- Detail panel/modal on selection: full bill info, payment history mini-chart, 
  notes, "Pay Now" / "Set Reminder" actions

### 5.3 Subscriptions
Dedicated view for recurring subscriptions specifically:
- Summary donut chart: subscription spend by category
- Grid of subscription cards: service icon, name, billing cycle, amount, 
  next billing date, active/paused toggle, small price-history sparkline
- AI-flagged cards: highlight subscriptions with detected price increases or 
  low/no recent usage
- "Savings Suggestions" section powered by the AI service layer

### 5.4 Payments
Calendar-first view of scheduled and completed payments:
- Month calendar grid (use `table_calendar` package, free) with colored dots 
  per day (scheduled/due soon/overdue)
- Tapping a date shows that day's bills in a bottom sheet/popover
- "This Week" upcoming payments list with quick-pay buttons
- Autopay management section: toggle autopay per biller

### 5.5 Budget Planning
- Overall budget usage as a large circular progress indicator with an 
  AI-generated caption ("at this pace you'll save $X by month end")
- Per-category budget rows with progress bars that shift color (indigo → 
  amber → red-ish) as usage approaches/exceeds the limit
- AI Budget Assistant card: suggests reallocations in plain language with 
  Apply/Dismiss actions
- 3-month budget vs actual comparison chart

### 5.6 Reports & Insights
- KPI row: Total Spend, Avg Monthly Bill, Top Category, Savings Rate
- 12-month spending trend area chart
- Category spend ranking (horizontal bar chart)
- AI-generated written summary paragraph with a "request deeper analysis" 
  action
- Year-over-year comparison table with delta indicators
- Export report as PDF (use the free `pdf` Dart package)

### 5.7 AI Assistant
Full-screen (and modal panel variant) chat interface:
- Centered chat column, greeting + suggested prompt chips 
  ("How much did I spend this month?", "Which subscription should I cancel?", 
  "Optimize next month's budget")
- User messages right-aligned (indigo filled bubble), AI messages left-aligned 
  (surface-colored card, purple sparkle avatar), AI responses can embed small 
  inline charts/data cards
- Sticky input bar at bottom
- Backed by a real API integration (Claude or Gemini, per section 2) with 
  access to the user's bill/subscription/budget data as context — implement 
  this as a proper backend-calling service, not a hardcoded demo. Since this 
  is Flutter, call the AI API from a lightweight backend function (e.g. a 
  free-tier **Firebase Cloud Function**) rather than directly from the client, 
  to keep API keys off the device.

### 5.8 Accounts & Integrations (Settings)
- Grid of integration cards (bank connections — implement as a pluggable, 
  mocked interface for the demo, since real bank aggregation APIs are not 
  free) with connect/disconnect status
- Connected accounts list with balances and sync status (mocked/demo data)
- Settings sub-navigation: Profile, Accounts, Integrations, Notifications, 
  Security

---

## 6. Data Model (Firestore collections — starting point, expand as needed)

Design Firestore collections roughly as:
- `users/{userId}` — profile, currency/locale preference
- `users/{userId}/bills/{billId}` — billerName, category, amount, dueDate, 
  recurrence, status (pending/paid/overdue), autopay boolean, notes
- `users/{userId}/subscriptions/{subId}` — links to a bill, billingCycle, 
  isActive, priceHistory array
- `users/{userId}/payments/{paymentId}` — billId, paidDate, amountPaid, 
  method
- `users/{userId}/budgets/{budgetId}` — category, monthlyLimit, month, year
- `categories/{categoryId}` — name, icon, color (can be a shared/global 
  collection)
- `users/{userId}/insights/{insightId}` — AI-generated insight records: type, 
  message, createdAt, relatedEntity
- `users/{userId}/integrations/{integrationId}` — provider, status, 
  lastSyncedAt (mocked)

Keep everything scoped under `users/{userId}` with Firestore Security Rules 
restricting read/write to the authenticated owner — this is free and 
essential even for a demo.

---

## 7. Folder Structure

Use a **feature-first** structure (not layer-first / not "one giant `screens/` 
folder"). This keeps each feature self-contained so the agent doesn't scatter 
related files across the project or dump everything into a couple of huge 
files. Follow this exactly:

```
billflow/
├── lib/
│   ├── main.dart                     # entry point, Firebase init, runApp
│   ├── app.dart                      # MaterialApp, theme, router wiring
│   ├── firebase_options.dart         # auto-generated by `flutterfire configure`
│   │
│   ├── core/
│   │   ├── theme/
│   │   │   ├── app_colors.dart       # color tokens from section 4
│   │   │   ├── app_text_styles.dart
│   │   │   └── app_theme.dart        # ThemeData.dark() built from tokens
│   │   ├── constants/
│   │   │   └── app_constants.dart
│   │   ├── router/
│   │   │   └── app_router.dart       # go_router route table
│   │   └── widgets/                  # SHARED, generic UI only:
│   │       ├── status_badge.dart     #   StatusBadge, MetricCard, AppButton,
│   │       ├── metric_card.dart      #   EmptyState, LoadingSpinner...
│   │       └── app_button.dart       #   nothing feature-specific goes here
│   │
│   ├── layout/
│   │   ├── app_shell.dart            # nav rail/drawer + top bar wrapper,
│   │   │                             #   every screen renders inside this
│   │   └── responsive_breakpoints.dart
│   │
│   ├── features/
│   │   ├── auth/
│   │   │   ├── screens/
│   │   │   │   ├── login_screen.dart
│   │   │   │   └── signup_screen.dart
│   │   │   ├── widgets/
│   │   │   └── auth_provider.dart    # Riverpod provider(s) for this feature
│   │   │
│   │   ├── dashboard/
│   │   │   ├── screens/
│   │   │   │   └── dashboard_screen.dart
│   │   │   ├── widgets/
│   │   │   │   ├── metric_card_row.dart
│   │   │   │   ├── ai_insights_card.dart
│   │   │   │   └── payment_trend_chart.dart
│   │   │   └── dashboard_provider.dart
│   │   │
│   │   ├── bills/
│   │   │   ├── screens/
│   │   │   │   └── bills_screen.dart
│   │   │   ├── widgets/
│   │   │   │   ├── bill_list_item.dart
│   │   │   │   └── add_bill_form.dart
│   │   │   ├── models/
│   │   │   │   └── bill_model.dart
│   │   │   └── bills_provider.dart
│   │   │
│   │   ├── subscriptions/            # same shape: screens/ widgets/ models/ provider
│   │   ├── payments/                 # same shape
│   │   ├── budget/                   # same shape
│   │   ├── reports/                  # same shape
│   │   │
│   │   ├── ai_assistant/
│   │   │   ├── screens/
│   │   │   │   └── ai_assistant_screen.dart
│   │   │   ├── widgets/
│   │   │   │   ├── chat_bubble.dart
│   │   │   │   └── suggested_prompt_chip.dart
│   │   │   ├── models/
│   │   │   │   └── chat_message_model.dart
│   │   │   └── ai_assistant_provider.dart
│   │   │
│   │   └── settings/                 # same shape
│   │
│   └── shared/
│       ├── models/                   # models used by 2+ features (User, Category)
│       └── services/
│           ├── firestore_service.dart  # generic Firestore read/write helpers
│           └── ai_service.dart         # abstract interface + Claude/Gemini impls
│
├── assets/
│   ├── icons/
│   └── images/
│
├── functions/                        # Firebase Cloud Functions — SEPARATE
│   ├── index.js                      #   Node.js project, not Dart. Holds the
│   └── package.json                  #   AI API calls (keeps API keys off-device)
│
├── firebase.json
├── firestore.rules
├── firestore.indexes.json
├── pubspec.yaml
└── test/
    └── (mirror the lib/ structure for tests)
```

**Rules the agent must follow — state these explicitly if it starts to drift:**
1. **One class per file**, filename in `snake_case` matching the class name 
   (`bill_list_item.dart` → `BillListItem`).
2. **No business logic inside `screens/` widgets.** Screens only lay out UI 
   and read from providers. Data fetching, filtering, and calculations live 
   in the feature's `*_provider.dart` or `shared/services/`.
3. **`core/widgets/` is for truly generic, reusable components only** 
   (used by 3+ features). If a widget is specific to one feature, it belongs 
   in that feature's own `widgets/` folder — don't dump everything into 
   `core/`.
4. **Every feature folder has the same shape**: `screens/`, `widgets/`, 
   `models/` (if it has its own data types), and one provider file. Don't 
   invent alternate structures per feature.
5. **`functions/` is a separate Node.js project** from the Flutter app — it 
   is not Dart code and should never be placed inside `lib/`.
6. Firestore/Firebase calls happen through `shared/services/`, never 
   directly inside a widget's `build()` method.
7. Keep `main.dart` and `app.dart` minimal — initialization and top-level 
   wiring only, no screen logic.

---

## 8. Build Instructions for the Agent

1. Scaffold the Flutter project (`flutter create billflow`), enable Web 
   support (`flutter config --enable-web` if needed), and set up the dark 
   `ThemeData` with the design tokens from section 4 first — every widget 
   should pull from this theme, not hardcoded colors.
2. Set up Firebase: create a free Firebase project, add Firestore, Auth, and 
   Hosting, and connect it via `firebase_core`/`firebase_auth`/
   `cloud_firestore` packages using FlutterFire CLI.
3. Build the shared navigation shell (responsive rail/drawer + top app bar) 
   as a reusable layout widget.
4. Build the Dashboard first as the reference screen for chart styling, card 
   patterns, and spacing rhythm.
5. Set up Firestore collections and seed them with realistic demo data (a 
   handful of bills, subscriptions, a few months of payment history) so 
   every screen has real content to render — either via a seed script or a 
   one-time "load demo data" dev button.
6. Build remaining screens in the order listed in section 5.
7. Implement Firebase Authentication (email/password + Google sign-in) — 
   both free — and lock Firestore access down with Security Rules.
8. Implement the AI Assistant and AI Insights as real API-backed features via 
   a Firebase Cloud Function that calls the chosen LLM API, structured so 
   insights are generated from the user's actual bill/spending data, not 
   hardcoded strings.
9. Ensure responsive layout across phone, tablet, and web/desktop breakpoints 
   using Flutter's layout tools — this should work out of the box given 
   Flutter's cross-platform nature, but verify each screen explicitly.
10. Every interactive element (buttons, toggles, filters) should be 
    functional — no dead UI.
11. Before shipping, double-check current Firebase and chosen AI API free-tier 
    limits (they change over time) to confirm the demo will run at $0.

Tone reminder for all copy and AI-generated text in the app: calm, direct, 
encouraging — "you're in control, you're not missing anything." Never 
alarmist, even for overdue bills or budget overages.