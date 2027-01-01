# Timechain

Desktop budgeting for **projections** and **actuals** — plan ahead, track spending, keep everything offline.

**Privacy first:** no accounts, no sign-up, no cloud sync, no bank linking. Your data stays on your device.

> **Status:** Windows beta (`v0.2.x`) — friend testing, not for sale yet.  
> Planned paid model: **one-time** (~$29–30), not a subscription. Early sales may be a simple download (license keys optional later).

---

## What it does

- **Projection engine** — recurring income / expenses / savings, timeline, paid/skip, running balance, safe-to-spend, remaining unpaid flow  
- **Schedule** — Plan list of projected series (Income / Expense / Savings), filters, ended series  
- **Outlook** — month-by-month plan in Projection and Combined modes: 3 / 6 / 12 months or a custom period of up to 12 months; Income / Expenses / Savings / Net with a chart, table, Total column, and category breakdown  
- **Actuals** — transactions, accounts, category spending, actual form templates (create / apply / edit / delete; never auto-post). Optional **notes** on transactions (description stays clean for filtering; note shows via icon + tooltip). **Copy** any transaction to open the add dialog pre-filled.  
- **Transactions: All / By month** — switch between the normal register and **By month**, a compact one-month view with the date on every row; month totals follow your filters  
- **Descriptions** — suggestions from past descriptions as you type; a matching description is saved with the existing spelling. **Settings → Descriptions** lets you search, rename, and merge descriptions, updating older transactions too  
- **Transfers** — move money between accounts without counting as income or expense (tap Transfer to filter the register)  
- **Savings** — category kind for “pay myself” outflows. Counts on the timeline and savings targets; excluded from living-cost spend, Budget Performance Total, and spend charts  
- **External (untracked) accounts** — multiple named transfer counterparties outside this budget’s net worth (archive/restore; not on Accounts charts)  
- **Fixed / Variable / Savings** — classify projected series; optional F/V badges and F/V/S mix (toggle F/V in Settings)  
- **Categories** — monthly **Set** budgets or targets from projection; Sets **roll forward** into a new month (clear or re-copy from the previous month if you need to); ‹ › month (up to next month); expand a category card to see the items behind its amount  
- **Analytics** — Budget / Activity / Comparison (targets, performance, 6-month trends as line / stack / table, spending detail rows, projected vs actual + totals, F/V/S mix, net transfers); optional Total bar color; **Category Budget History** on Budget compares spending with budget over 6 months; **Description History** on Activity shows spending by description across months; show, hide and reorder cards with **Cards**  
- **Dashboards** — projection story (current → remaining → projected / safe-to-spend); actuals in/out plus **net by month** (3 / 6 / 12 months; default 6)  
- **Month dashboard** — Dashboards → Month in every mode: Income / Expenses / Savings / Net, expandable category table with bars, and a side column for what's still coming and biggest spending or planned items  
- **Calendar** — sidebar screen in every mode; Sunday–Saturday **Grid** or **Agenda** with daily and weekly nets; click a day to see details and **Mark paid** / **Skip** / **Undo** planned items  
- **Navigation and shortcuts** — switch modes from the sidebar mode menu; Add button or **Ctrl+N**, **Ctrl+Shift+N** for a planned item, **Ctrl+F** for search; shared month across screens  
- **Tools** — debt repayment & savings/growth calculators (what-if only; remember last inputs per account; export schedule CSV)  
- **Wide desktop layout** — readable main column; **side rails** on most screens when the window is wide  
- **Remembered views** — filters and view choices stay as you switch screens and reset when the app restarts  
- **Modes** — Combined · Projection only · Actuals only; switching back from Actuals only restores the previous "Use projection as default budget" setting  
- **Combined nav** — Overview / Plan / Actuals groups; Guide · Tools · Settings as footer chips  
- **Multi-budget files** — library folder, switch (including recent files), open a `.db` from anywhere, save as a copy  
- **Import / export** — CSV and paste import for transactions; CSV export (transactions + projections + calculator schedules)  
- **Guide** — in-app User Guide, Glossary, and About (with search)  

---

## Who it’s for

People who want a **forward cashflow timeline** (“can I make it to payday?”) on a desktop, without linking a bank or creating an online account.

It is **not** a Mint/YNAB/Monarch replacement with bank sync, mobile-first design, or household cloud sharing.

---

## Platforms

| Platform | Status |
|----------|--------|
| **Windows** | Primary beta builds (GitHub Releases zip) |
| **macOS** | Unsigned CI artifact available on Releases (System Settings → Privacy & Security → Open Anyway) |
| Mobile | Not in scope for v0.x |

---

## Install (Windows beta)

1. Open **Releases** on this repo and download the latest **Windows zip** (not the source tree).  
2. Unzip anywhere (e.g. `Downloads/Timechain`).  
3. Run the `.exe` inside the folder (name matches the build; often still `budget_app.exe` until renamed).  

Windows may show **SmartScreen** (“Windows protected your PC”) because the build is **unsigned**. Choose **More info** → **Run anyway** if you trust this repo.

### macOS (friend beta)

1. Download the **macOS** artifact from the same Release (or Actions).  
2. Unzip, then open the app. It may be named `budget_app`.  
3. If macOS says **“budget_app” Not Opened** because **Apple could not verify** it is free of malware, click **Done**, not **Move to Trash**. That warning means the beta is unsigned and not notarized. It does not mean Apple found malware.  
4. Open the **Apple menu → System Settings → Privacy & Security**, then scroll down to **Security**.  
5. Next to the note that the app was blocked, click **Open Anyway**, confirm, and enter the Mac password if asked.  
6. After that, the app opens with a normal double-click. **Open Anyway** is only shown for about an hour after the blocked launch. If it is missing, open the app again, click **Done**, and go back to Privacy & Security.  
7. On macOS Sequoia and later, **Right-click → Open** no longer gets past this warning.  
8. Notarization is **not** done for beta.

**Updating:** download the newer zip and replace the app folder. Your budget files stay under the app documents path (see below)—they are not inside the zip.

---

## Data location

Budgets are **local SQLite** (`.db`) files. By default they live under the app documents area (e.g. a `BudgetApp` / `budgets` folder).  

In **Settings** you can:

- Create or **switch** budgets (library list + recent files)  
- Choose a **library folder**  
- **Open** a `.db` from another location  
- **Save as** (copy the current file and switch to it)  
- Import / export CSV  

Calculator presets are stored **inside each budget file** (switching budgets switches those inputs too).

There is **no remote backup** — copy your `.db` files yourself if they matter.

---

## Themes

| Scheme | Notes |
|--------|--------|
| Default Blue | Calm baseline |
| Warcraft | Bold accent theme |
| Tokyo Neon Nights | High-contrast accents |
| Mono | Neutral chrome (status colors still used for meaning) |

**Light / dark** is independent of color scheme. Additional schemes may exist in the build for testing and are not always listed in Settings.

---

## Savings vs Transfer (quick rule)

- **Schedule → Savings** — you plan to set money aside on a date. It leaves the projection pile. It is not living-cost spend.  
- **Actuals → Transfer** — money moved between accounts (including Untracked). Balances change; no spend, no savings-target fill.  
- **Actuals → Type Savings** — optional. Use when you want that outflow to count toward a savings *category* target and you are not booking a transfer between tracked accounts.

Details are in the in-app **Guide**.

---

## Sets and months (quick rule)

- A **Set** is a budget for one category for **one calendar month**.  
- Opening a month that has no Sets **copies** the latest earlier month that did. After that, the two months are independent.  
- Categories header: **Clear Sets (use projection)** or **Re-copy previous month**.  
- The Month dashboard, Calendar, Categories, Analytics, Outlook, Transactions (By month), and the projection budget rail share the same month. You can step **one month into the future**.  
- Projection From/To chips do **not** change that month. Actuals dashboard (and its rail) use their own this / last / custom range.

---

## External / untracked (quick rule)

Use **Transfer** with an **external** account as the other side when money leaves or enters places you don’t fully track in this file (brokerage, kids’ accounts, etc.).

- Does **not** count as income or expense  
- Does **not** appear on tracked Accounts / net worth  
- Multiple named externals; archive instead of hard delete; at least one always kept  
- Manage under **Accounts** (not Settings)  
- To track a real balance here, add a normal **asset** or **liability** account instead  

---

## Tools (quick rule)

Debt and savings calculators are **what-if only**. They never post transactions or change balances. Press **Calculate** to run; last inputs are remembered (including per linked account).

---

## Desktop layout (quick note)

On a large monitor the main column stays at a comfortable width so lists and cards don’t stretch edge-to-edge. If you widen the window further, **side panels** may appear with extra context (optional; everything important stays in the main view).

Rails can filter the main list where it matters (e.g. tap a category on the Transactions rail).

Monthly recurrence uses a **preferred day of month** and clamps to the last valid day (e.g. the 31st → 30th in shorter months, 28/29 in February)—not the 1st of the next month. Weekly and bi-weekly steps are calendar-day safe (no DST shift).

The projection timeline is **account-agnostic** on purpose: “will we make it to payday?” not a full multi-ledger forecast.

---

## Versioning

| Kind | Example | Meaning |
|------|---------|---------|
| **App version** | `0.2.13` / `0.2.x` | User-facing, GitHub release tags |
| **Build number** | `+N` in `pubspec.yaml` | Monotonic package build; does not reset |
| **DB schema** | `20` | Internal migrations only (includes `is_savings` on categories); unchanged in v0.2.13 |

---

## Development

```bash
flutter pub get
flutter run -d windows