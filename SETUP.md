# ΛΘ Chapter Website: Setup Guide (no coding experience needed)

You are building a **website** (not an app store app). Members open a link on their phone and can add it to the Home Screen. All money still moves by e-transfer. The website only records and approves.

## What each piece does

| Piece | Job | Cost |
|---|---|---|
| **Supabase** | The database and the logins. The real records live here. | Free (Pro is $25 USD/month later) |
| **GitHub** | Stores the website files. **Codespaces** is the free editor in your browser. | Free |
| **GitHub Pages** | Puts the website online at a link. | Free |
| **Google Sheet** | A neat, read-only copy of the ledger: debits, credits, one tab per school year. | Free |
| **Chapter email** | Where receipt photos get emailed (not stored in the website). | Free |

**The flow:** Officer submits a receipt → Quaestor approves → Quaestor e-transfers the money → Quaestor taps "Mark paid" and enters the e-transfer reference → that becomes a **debit** in the ledger. Party/event money coming in is entered on the **Revenue** tab → that becomes a **credit**. Every 15 minutes the Google Sheet updates itself.

## The files you were given

| File | What it is |
|---|---|
| `schema.sql` | Builds the database and its security rules. Paste into Supabase once. |
| `index.html` | The whole website. |
| `config.js` | The one file you edit: your Supabase address, keys and chapter email. |
| `manifest.json` | Lets people add the site to their Home Screen. |
| `sheet-sync.gs` | The Google Sheet updater. Paste into Google Apps Script. |

---

## PART 1: Create the Supabase database (15 minutes)

1. Go to **supabase.com** → **Start your project** → sign in with GitHub (easiest) or email.
2. Click **New project**.
   - **Name:** `lambda-theta`
   - **Database password:** click *Generate*, then **save it in a password manager**. You rarely need it, but you cannot see it again.
   - **Region:** choose **Canada (Central)**. Your members' data stays in Canada.
   - Click **Create new project**. Wait ~2 minutes.
3. **Build the tables.** Left menu → **SQL Editor** → **New query**. Open `schema.sql` on your computer, copy **everything**, paste it in, click **Run**. You should see "Success. No rows returned". If you see a red error, send me the message.
4. **Turn off email confirmation** (the Consul's approval is your gate instead, and this avoids Supabase's tiny free email limit):
   Left menu → **Authentication** → **Sign In / Providers** (may be called *Providers*) → **Email** → switch **Confirm email** to **off** → **Save**.
5. **Copy two values** you need later. Left menu → **Project Settings** (gear icon) → **API Keys** (or **API**):
   - **Project URL** — looks like `https://abcdxyz.supabase.co`
   - **Publishable key** (older name: **anon public**) — a long text. This one is safe to put in the website.
   - There is also a **Secret key** (older name: **service_role**). **Never** put this in the website or GitHub. It is only used in Part 5.

## PART 2: Put the files on GitHub and open Codespaces (15 minutes)

1. Go to **github.com**, sign in (make a free account if needed). Use a **chapter email**, not your personal one, so the account survives your graduation.
2. Click **+** (top right) → **New repository**.
   - **Name:** `lambda-theta-app`
   - Choose **Public** (required for free GitHub Pages). This is safe: the files contain no financial data. The money records are in Supabase, protected by login.
   - Tick **Add a README file** → **Create repository**.
3. On your new repository page: green **Code** button → **Codespaces** tab → **Create codespace on main**. A VS Code editor opens in your browser (takes ~1 minute).
4. **Add the files.** On the left is the **Explorer** panel listing `README.md`. Drag these 4 files from your computer into that panel: `index.html`, `config.js`, `manifest.json`, `schema.sql` (keep a copy of the schema as a record). Also add `SETUP.md` and `sheet-sync.gs` so the next Quaestor has them. If asked to *Copy* or *Move*, choose **Copy**.
   *(No drag and drop? Click the "New File" icon in Explorer, type the file name, paste the contents, press Ctrl+S / Cmd+S.)*
5. **Edit `config.js`.** Click it in Explorer and replace:
   - `https://YOUR-PROJECT-ID.supabase.co` → your **Project URL**
   - `YOUR-ANON-OR-PUBLISHABLE-KEY` → your **Publishable key**
   - `receipts@yourchapter.ca` → your chapter inbox address
   - Leave `SHEET_URL` empty for now. Save with Ctrl+S / Cmd+S.
6. **Save to GitHub.** Click the **Source Control** icon (the branch symbol, 3rd on the left bar). Type a message like `first version` → click **Commit** → click **Sync Changes** (confirm if asked).
7. *(Optional preview.)* In the Codespace menu: **Terminal → New Terminal**, type `python3 -m http.server 8000` and press Enter. A pop-up offers **Open in Browser**. Press Ctrl+C in the terminal when done.

## PART 3: Make it a live website (5 minutes)

1. On your repository page on github.com: **Settings** → **Pages** (left menu).
2. Under **Build and deployment** → **Source:** *Deploy from a branch*. **Branch:** `main`, folder `/ (root)` → **Save**.
3. Wait 1–2 minutes and refresh. A box says *Your site is live at* `https://YOURNAME.github.io/lambda-theta-app/`. That is your link.
4. **Tell Supabase the link:** Supabase → **Authentication** → **URL Configuration** → set **Site URL** to that link → **Save**.
5. **Home Screen:** on iPhone, open the link in Safari → Share → **Add to Home Screen**. On Android, Chrome → ⋮ → **Install app / Add to Home screen**.

## PART 4: Create the first accounts (10 minutes)

New accounts start **locked** until the Consul approves them. The very first Consul has to be unlocked by you, once.

1. Open your website → **Create an account** → enter your email, a password, your name, position **Consul** → **Create account**. You will see "Waiting for the Consul".
2. In Supabase: **SQL Editor** → **New query**, paste this (use your email), **Run**:
   ```sql
   update public.profiles
      set active = true, position_name = 'Consul', role = 'president'
    where email = 'YOUR-EMAIL-HERE';
   ```
3. On the website tap **Check again**. You now see **Ledger** and **People** tabs.
4. The Quaestor creates an account choosing **Quaestor**. You open **People**, pick the position, tap **Approve**. Everyone else does the same. Approving someone into a position that is already held **removes the old holder's access automatically**: that is your handover.
5. **Testing alone?** Use Gmail "plus" addresses, which all land in your one inbox: `you+consul@gmail.com`, `you+quaestor@gmail.com`, `you+social@gmail.com`. Use a private/incognito window for each account.

## PART 5: Connect the Google Sheet (15 minutes)

1. Go to **sheets.google.com** → new blank spreadsheet → name it `ΛΘ Chapter Ledger`. Use the chapter Google account.
2. **Extensions → Apps Script**. Delete the sample code. Paste all of `sheet-sync.gs`. Click the disk icon to save.
3. Click the **gear icon (Project Settings)** on the left → scroll to **Script Properties** → **Add script property** twice:
   - `SUPABASE_URL` = your Project URL
   - `SUPABASE_SERVICE_KEY` = your **Secret key** (service_role)
   → **Save script properties**.
4. Go back to the code (`<>` icon). In the toolbar choose the function **syncLedger** and click **Run**. Google asks for permission: **Review permissions** → pick your account → if you see "Google hasn't verified this app": **Advanced → Go to (project name) (unsafe)** → **Allow**. This is your own script, so this is expected.
5. Return to the spreadsheet and reload the page. A **Chapter** menu appears. Click **Chapter → Turn on automatic sync (every 15 min)**. Use **Chapter → Sync now** any time you want it instantly.
6. Copy the spreadsheet's link and paste it into `SHEET_URL` in `config.js` (then commit and sync again). The Ledger tab gets an **Open Google Sheet** button.

**How the Sheet looks:** a tab per school year (September to August) such as `FY 2026-27`, with Date, Description, Category, Event, Debit, Credit, Running balance, e-transfer ref and receipt number. Each new year starts with a **"Carried forward"** row, so the balance continues. A **Summary** tab shows each year's opening, credits, debits, closing balance, and totals per category.

**Important Sheet rules**
- The Sheet is a **read-only mirror**. Do not type in the `FY` tabs: they are rewritten each sync. Fix mistakes in the website with **Reverse** instead.
- **Anyone who can edit the Sheet can open Apps Script and see your Secret key.** Give *edit* access to only the Quaestor and Consul. Everyone else (advisors, alumni board) gets *view only*.
- If the key ever leaks: Supabase → Project Settings → API Keys → regenerate the secret key and update the Script Property.

## PART 6: Using it day to day

**Officer (any position):** Receipts tab → fill in title, category, amount → **Submit**. A screen shows the reference (for example `R-0143`) and a button that opens your email with the subject already written (`R-0143 · Social Chairman · $64.20`). Attach the receipt photo and send it to the chapter inbox. If rejected or questioned, tap **Edit and resubmit** / **Reply**.

**Quaestor:**
1. **Approve** tab: check the photo in the chapter inbox (search the `R-` number) → **Approve**, **Ask** or **Reject** (a reason is required).
2. **Pay** tab: send the e-transfer from the bank, then tap **Mark paid** and enter the e-transfer reference → a debit appears in the ledger.
3. **Revenue** tab: for a party, event, fundraiser, dues payment or donation → choose the **type**, type the **event name** (e.g. "Halloween party"), the **amount received**, the date and the e-transfer reference → **Add to the ledger** → a credit appears. Use type **Opening balance** once to enter the starting bank balance for the year. The page also shows **Revenue by event** totals.
4. **Ledger** tab: choose a school year, **Download spreadsheet (CSV)**, or **Reverse** a wrong entry (a reason is required; the original row stays).

**Consul:** People tab approves new accounts and hands over positions; Ledger tab is read-only.

**Each September (handover):** the outgoing officer's account is replaced when the Consul approves the new person into the position. No data is lost. The Sheet starts a new `FY` tab automatically on the first September entry.

## PART 7: Test before real money (do this for 2 weeks)

- [ ] Sign up 3 test accounts (Consul, Quaestor, Social Chairman). Approve them in People.
- [ ] Social Chairman submits a receipt → Quaestor **Rejects** → Social Chairman resubmits → Quaestor **Approves** → **Mark paid** with a fake reference.
- [ ] Ledger shows a **debit** with the `R-` number.
- [ ] Revenue tab: add a "Test party" of $100 → ledger shows a **credit**.
- [ ] **Reverse** the test party → balance returns.
- [ ] Open the Google Sheet → **Chapter → Sync now** → check the FY tab and Summary.
- [ ] Log in as the Social Chairman and confirm there is **no** Ledger, Approve or People tab.
- [ ] Delete the test accounts (Supabase → Authentication → Users) and clear test rows before real use: Supabase → **SQL Editor**: `delete from public.ledger; delete from public.receipts;` (only do this **before** real money; afterwards the ledger is meant to be permanent).

## What is NOT built yet (next phases)

Budgets with overspend blocking, dues and charges tracking, exec/AC chats, wall polls, calendar and RSVPs, alumni blog, automatic receipt emailing. The demo shows how each one should look. Phase 1 (this guide) covers the money: receipts, approvals, payments, revenue and the Google Sheet.

## Keeping it alive and safe

- **Free Supabase projects pause after about a week with no activity.** Someone should log in weekly, or upgrade to Pro ($25 USD/month) once the chapter relies on it.
- **Monthly backup:** Ledger tab → Download spreadsheet (CSV) → save it in the chapter Google Drive.
- Put the GitHub, Supabase and Google accounts under a **chapter email** and write the logins in a shared password manager, so the next Quaestor can take over.
- Turn on two-step login for the Quaestor and Consul on Supabase, GitHub and Google.

## If something goes wrong

| Problem | Fix |
|---|---|
| Page says "Setup needed" | `config.js` still has the placeholder text. Edit it, commit and sync. |
| Blank page after saving | Wait 2 minutes for GitHub Pages, then hard refresh. |
| "Email not confirmed" at sign-in | Redo Part 1 step 4 (turn **Confirm email** off), then create the account again. |
| "Your account is not allowed to submit receipts" | The account is not approved yet, or holds Member/Alumni. |
| "new row violates row-level security" | The account's role cannot do that action. Check its position in People. |
| Sheet says "Supabase said 401" | The Secret key in Script Properties is wrong. Paste it again. |
| Sheet says "Add SUPABASE_URL..." | Part 5 step 3 was skipped. |
| New entry not in the Sheet | Wait up to 15 minutes or use **Chapter → Sync now**. |
