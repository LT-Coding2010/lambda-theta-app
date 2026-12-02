-- =====================================================================
--  ΛΘ Chapter App: database setup (run ONCE in Supabase > SQL Editor)
--  Safe to read top to bottom. Every table is locked down with
--  "row level security": the website can only see what its role allows.
-- =====================================================================

-- ---------- 1. PEOPLE ------------------------------------------------
create table public.profiles (
  id                 uuid primary key references auth.users(id) on delete cascade,
  email              text,
  full_name          text not null default '',
  requested_position text,                       -- what they asked for when signing up
  position_name      text,                       -- what the Consul actually assigned
  role               text not null default 'member'
                     check (role in ('president','vp','quaestor','exec','ac','member','alumni')),
  active             boolean not null default false,   -- false = waiting for Consul approval
  created_at         timestamptz not null default now()
);
alter table public.profiles enable row level security;

-- Who am I? (returns null if the account is not approved yet)
create or replace function public.my_role() returns text
language sql security definer stable set search_path = public as
$$ select role from public.profiles where id = auth.uid() and active = true $$;

-- Every new sign-up gets a profile row automatically (inactive until approved)
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id, email, full_name, requested_position)
  values (new.id, new.email,
          coalesce(new.raw_user_meta_data->>'full_name', ''),
          new.raw_user_meta_data->>'requested_position');
  return new;
end $$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

create policy "read own profile, or Quaestor/Consul read all" on public.profiles
  for select using (id = auth.uid() or public.my_role() in ('quaestor','president'));

create policy "only the Consul edits profiles" on public.profiles
  for update using (public.my_role() = 'president')
  with check (public.my_role() = 'president');

-- ---------- 2. RECEIPTS ----------------------------------------------
create table public.receipts (
  id             bigserial primary key,
  submitted_by   uuid not null references public.profiles(id),
  submitter_name text,
  position_name  text not null,
  title          text not null,
  notes          text,
  category       text not null,
  amount         numeric(10,2) not null check (amount > 0),
  status         text not null default 'pending'
                 check (status in ('pending','approved','rejected','asked','paid')),
  reason         text,            -- Quaestor's reason when rejecting / asking
  reply          text,            -- member's answer to a question
  etransfer_ref  text,
  created_at     timestamptz not null default now(),
  reviewed_at    timestamptz,
  paid_on        date
);
alter table public.receipts enable row level security;

create policy "see own receipts; Quaestor/Consul see all" on public.receipts
  for select using (submitted_by = auth.uid() or public.my_role() in ('quaestor','president'));

create policy "approved officers submit receipts" on public.receipts
  for insert with check (submitted_by = auth.uid() and public.my_role() is not null);

-- An officer may only edit a receipt that was rejected / questioned, and only to resubmit it
create policy "resubmit own rejected or questioned receipt" on public.receipts
  for update using (submitted_by = auth.uid() and status in ('rejected','asked'))
  with check (submitted_by = auth.uid() and status = 'pending');

-- On insert: ignore whatever the browser sent for identity/status and use the real values
create or replace function public.receipts_bi() returns trigger
language plpgsql security definer set search_path = public as $$
declare p public.profiles;
begin
  select * into p from public.profiles where id = auth.uid() and active = true;
  if not found or p.position_name is null or p.position_name in ('Member','Alumni') then
    raise exception 'Your account is not allowed to submit receipts';
  end if;
  new.submitted_by   := p.id;
  new.submitter_name := p.full_name;
  new.position_name  := p.position_name;
  new.status         := 'pending';
  new.reason := null; new.reply := null; new.etransfer_ref := null;
  new.reviewed_at := null; new.paid_on := null;
  return new;
end $$;
create trigger receipts_before_insert before insert on public.receipts
  for each row execute function public.receipts_bi();

-- On update: officers can change the details, never who/what/status fields
create or replace function public.receipts_bu() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if public.my_role() is distinct from 'quaestor' then
    new.submitted_by   := old.submitted_by;
    new.submitter_name := old.submitter_name;
    new.position_name  := old.position_name;
    new.etransfer_ref  := old.etransfer_ref;
    new.reviewed_at    := old.reviewed_at;
    new.paid_on        := old.paid_on;
  end if;
  return new;
end $$;
create trigger receipts_before_update before update on public.receipts
  for each row execute function public.receipts_bu();

-- ---------- 3. LEDGER (the debits and credits) -----------------------
-- Append-only: nobody can edit or delete a row. Mistakes are fixed with a reversal.
create table public.ledger (
  id          bigserial primary key,
  entry_date  date not null default current_date,
  description text not null,
  category    text not null,
  event_name  text,                       -- e.g. "Halloween party"
  event_type  text,                       -- Party / Event / Fundraiser / Dues / Donation ...
  debit       numeric(12,2) not null default 0 check (debit  >= 0),   -- money OUT
  credit      numeric(12,2) not null default 0 check (credit >= 0),   -- money IN
  reference   text,                       -- e-transfer reference
  receipt_ref text,                       -- e.g. R-0142
  receipt_id  bigint references public.receipts(id),
  source      text not null check (source in ('receipt','revenue','reversal')),
  note        text,
  reverses    bigint references public.ledger(id),
  created_by  uuid references public.profiles(id),
  created_at  timestamptz not null default now(),
  check (not (debit > 0 and credit > 0))
);
create unique index ledger_one_reversal on public.ledger (reverses) where reverses is not null;
alter table public.ledger enable row level security;

create policy "Quaestor and Consul read the ledger" on public.ledger
  for select using (public.my_role() in ('quaestor','president'));
-- (no insert / update / delete policies on purpose: only the functions below write to it)

-- ---------- 4. THE ONLY WAYS MONEY MOVES (all Quaestor-only) ---------

-- Approve / reject / ask a question about a pending receipt
create or replace function public.review_receipt(p_id bigint, p_action text, p_reason text default null)
returns void language plpgsql security definer set search_path = public as $$
begin
  if public.my_role() <> 'quaestor' then raise exception 'Only the Quaestor can do this'; end if;
  if p_action not in ('approve','reject','ask') then raise exception 'Unknown action'; end if;
  if p_action <> 'approve' and coalesce(trim(p_reason), '') = '' then
    raise exception 'A reason is required';
  end if;
  update public.receipts
     set status = case p_action when 'approve' then 'approved'
                                when 'reject'  then 'rejected'
                                else 'asked' end,
         reason = case when p_action = 'approve' then null else trim(p_reason) end,
         reviewed_at = now()
   where id = p_id and status = 'pending';
  if not found then raise exception 'That receipt is no longer pending'; end if;
end $$;

-- After you send the e-transfer: mark paid. This writes the DEBIT in the ledger.
create or replace function public.mark_paid(p_id bigint, p_etransfer text)
returns void language plpgsql security definer set search_path = public as $$
declare r public.receipts;
begin
  if public.my_role() <> 'quaestor' then raise exception 'Only the Quaestor can do this'; end if;
  if coalesce(trim(p_etransfer), '') = '' then raise exception 'Enter the e-transfer reference'; end if;
  select * into r from public.receipts where id = p_id and status = 'approved' for update;
  if not found then raise exception 'That receipt is not waiting for payment'; end if;
  update public.receipts set status = 'paid', etransfer_ref = trim(p_etransfer), paid_on = current_date
   where id = p_id;
  insert into public.ledger (entry_date, description, category, debit, credit, reference,
                             receipt_ref, receipt_id, source, created_by)
  values (current_date, r.title || ' · ' || r.position_name, r.category, r.amount, 0,
          trim(p_etransfer), 'R-' || lpad((r.id + 140)::text, 4, '0'), r.id, 'receipt', auth.uid());
end $$;

-- Record money coming IN: a party, an event, a fundraiser, dues, or the opening balance
create or replace function public.add_revenue(p_date date, p_type text, p_event text,
                                              p_amount numeric, p_reference text, p_note text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if public.my_role() <> 'quaestor' then raise exception 'Only the Quaestor can do this'; end if;
  if p_amount is null or p_amount <= 0 then raise exception 'Enter an amount above zero'; end if;
  if coalesce(trim(p_event), '') = '' then raise exception 'Enter a name for the event or source'; end if;
  insert into public.ledger (entry_date, description, category, event_name, event_type,
                             debit, credit, reference, source, note, created_by)
  values (coalesce(p_date, current_date),
          case when p_type = 'Opening balance' then 'Opening balance'
               else p_type || ' revenue · ' || trim(p_event) end,
          case when p_type = 'Opening balance' then 'Opening' else 'Revenue' end,
          trim(p_event), p_type, 0, p_amount, nullif(trim(p_reference), ''), 'revenue',
          nullif(trim(p_note), ''), auth.uid());
end $$;

-- Fix a mistake: adds an opposite entry. The original row is never touched.
create or replace function public.reverse_entry(p_id bigint, p_reason text)
returns void language plpgsql security definer set search_path = public as $$
declare e public.ledger;
begin
  if public.my_role() <> 'quaestor' then raise exception 'Only the Quaestor can do this'; end if;
  if coalesce(trim(p_reason), '') = '' then raise exception 'A reason is required'; end if;
  select * into e from public.ledger where id = p_id;
  if not found then raise exception 'Entry not found'; end if;
  if e.reverses is not null then raise exception 'That entry is already a reversal'; end if;
  insert into public.ledger (entry_date, description, category, event_name, event_type,
                             debit, credit, reference, receipt_ref, receipt_id, source, note,
                             reverses, created_by)
  values (current_date, 'REVERSAL: ' || e.description, e.category, e.event_name, e.event_type,
          e.credit, e.debit, e.reference, e.receipt_ref, e.receipt_id, 'reversal',
          trim(p_reason), e.id, auth.uid());
exception when unique_violation then
  raise exception 'That entry was already reversed';
end $$;

-- Lock the functions to logged-in users (they still check the role inside)
revoke execute on function public.review_receipt(bigint,text,text) from public, anon;
revoke execute on function public.mark_paid(bigint,text) from public, anon;
revoke execute on function public.add_revenue(date,text,text,numeric,text,text) from public, anon;
revoke execute on function public.reverse_entry(bigint,text) from public, anon;
grant  execute on function public.review_receipt(bigint,text,text) to authenticated;
grant  execute on function public.mark_paid(bigint,text) to authenticated;
grant  execute on function public.add_revenue(date,text,text,numeric,text,text) to authenticated;
grant  execute on function public.reverse_entry(bigint,text) to authenticated;
