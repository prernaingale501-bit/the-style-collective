
-- ========== ENUMS ==========
create type public.app_role as enum ('admin','vendor','customer');
create type public.vendor_status as enum ('pending','approved','rejected','suspended','docs_requested');
create type public.product_status as enum ('draft','pending','approved','rejected');
create type public.order_status as enum ('pending','confirmed','processing','shipped','delivered','cancelled','returned');
create type public.payment_status as enum ('pending','paid','failed','refunded','partially_refunded');
create type public.return_status as enum ('requested','approved','rejected','picked_up','refunded');
create type public.refund_status as enum ('pending','processed','failed');
create type public.payout_status as enum ('pending','processing','paid','failed');

create or replace function public.set_updated_at() returns trigger language plpgsql set search_path = public as $$
begin new.updated_at = now(); return new; end $$;

-- ========== PROFILES & ROLES ==========
create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text,
  email text,
  phone text,
  avatar_url text,
  gender text,
  date_of_birth date,
  loyalty_points integer not null default 0,
  referral_code text unique,
  referred_by uuid,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
grant select on public.profiles to authenticated;
grant update (full_name, phone, avatar_url, gender, date_of_birth) on public.profiles to authenticated;
grant all on public.profiles to service_role;
alter table public.profiles enable row level security;
create trigger profiles_updated before update on public.profiles for each row execute function public.set_updated_at();

create table public.user_roles (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  role public.app_role not null,
  created_at timestamptz not null default now(),
  unique (user_id, role)
);
grant select on public.user_roles to authenticated;
grant all on public.user_roles to service_role;
alter table public.user_roles enable row level security;

create table public.admin_emails (email text primary key);
grant all on public.admin_emails to service_role;
alter table public.admin_emails enable row level security;

create or replace function public.has_role(_user_id uuid, _role public.app_role)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.user_roles where user_id = _user_id and role = _role)
$$;

create or replace function public.is_trusted() returns boolean language sql stable security definer set search_path = public as $$
  select auth.uid() is null
      or coalesce(current_setting('app.trusted', true), '') = '1'
      or public.has_role(auth.uid(), 'admin')
$$;

create policy "Own profile or admin read" on public.profiles for select to authenticated
  using (id = auth.uid() or public.has_role(auth.uid(),'admin'));
create policy "Own profile update" on public.profiles for update to authenticated
  using (id = auth.uid()) with check (id = auth.uid());

create policy "Own roles or admin read" on public.user_roles for select to authenticated
  using (user_id = auth.uid() or public.has_role(auth.uid(),'admin'));

-- ========== VENDORS ==========
create table public.vendors (
  id uuid primary key default gen_random_uuid(),
  user_id uuid unique,
  business_name text not null,
  slug text not null unique,
  business_type text not null default 'individual',
  description text,
  logo_url text,
  banner_url text,
  city text not null default '',
  state text not null default '',
  status public.vendor_status not null default 'pending',
  admin_note text,
  commission_rate numeric(5,2) not null default 12 check (commission_rate >= 0 and commission_rate <= 60),
  terms_accepted boolean not null default false,
  approved_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
grant select on public.vendors to anon;
grant select, insert, update on public.vendors to authenticated;
grant all on public.vendors to service_role;
alter table public.vendors enable row level security;
create trigger vendors_updated before update on public.vendors for each row execute function public.set_updated_at();

create table public.vendor_kyc (
  vendor_id uuid primary key references public.vendors(id) on delete cascade,
  owner_name text not null,
  email text not null,
  phone text not null,
  address_line text not null,
  pincode text not null,
  gst_number text not null,
  pan_number text not null,
  bank_account_name text not null,
  bank_account_number text not null,
  bank_ifsc text not null,
  bank_name text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
grant select, insert, update on public.vendor_kyc to authenticated;
grant all on public.vendor_kyc to service_role;
alter table public.vendor_kyc enable row level security;
create trigger vendor_kyc_updated before update on public.vendor_kyc for each row execute function public.set_updated_at();

create table public.vendor_documents (
  id uuid primary key default gen_random_uuid(),
  vendor_id uuid not null references public.vendors(id) on delete cascade,
  doc_type text not null,
  file_path text not null,
  file_name text,
  status text not null default 'submitted',
  created_at timestamptz not null default now()
);
grant select, insert, delete on public.vendor_documents to authenticated;
grant all on public.vendor_documents to service_role;
alter table public.vendor_documents enable row level security;

create or replace function public.my_vendor_id() returns uuid language sql stable security definer set search_path = public as $$
  select id from public.vendors where user_id = auth.uid() limit 1
$$;
create or replace function public.is_approved_vendor() returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.vendors where user_id = auth.uid() and status = 'approved')
$$;

create policy "Approved vendors public" on public.vendors for select to anon, authenticated
  using (status = 'approved' or user_id = auth.uid() or public.has_role(auth.uid(),'admin'));
create policy "Register as vendor" on public.vendors for insert to authenticated
  with check (user_id = auth.uid() and status = 'pending');
create policy "Vendor updates own store" on public.vendors for update to authenticated
  using (user_id = auth.uid() or public.has_role(auth.uid(),'admin'))
  with check (user_id = auth.uid() or public.has_role(auth.uid(),'admin'));

create policy "KYC owner or admin read" on public.vendor_kyc for select to authenticated
  using (vendor_id = public.my_vendor_id() or public.has_role(auth.uid(),'admin'));
create policy "KYC owner insert" on public.vendor_kyc for insert to authenticated
  with check (vendor_id = public.my_vendor_id());
create policy "KYC owner update" on public.vendor_kyc for update to authenticated
  using (vendor_id = public.my_vendor_id() or public.has_role(auth.uid(),'admin'))
  with check (vendor_id = public.my_vendor_id() or public.has_role(auth.uid(),'admin'));

create policy "Docs owner or admin read" on public.vendor_documents for select to authenticated
  using (vendor_id = public.my_vendor_id() or public.has_role(auth.uid(),'admin'));
create policy "Docs owner insert" on public.vendor_documents for insert to authenticated
  with check (vendor_id = public.my_vendor_id());
create policy "Docs owner delete" on public.vendor_documents for delete to authenticated
  using (vendor_id = public.my_vendor_id() or public.has_role(auth.uid(),'admin'));

-- Protect admin-only vendor fields
create or replace function public.protect_vendor_fields() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if public.is_trusted() then return new; end if;
  new.user_id := old.user_id;
  new.commission_rate := old.commission_rate;
  new.admin_note := old.admin_note;
  new.approved_at := old.approved_at;
  -- vendors may only resubmit after a docs request
  if new.status <> old.status and not (old.status in ('docs_requested','rejected') and new.status = 'pending') then
    new.status := old.status;
  end if;
  return new;
end $$;
create trigger vendors_protect before update on public.vendors for each row execute function public.protect_vendor_fields();

-- ========== CATALOG ==========
create table public.categories (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  slug text not null unique,
  parent_id uuid references public.categories(id) on delete set null,
  image_url text,
  description text,
  sort_order integer not null default 0,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);
grant select on public.categories to anon;
grant select, insert, update, delete on public.categories to authenticated;
grant all on public.categories to service_role;
alter table public.categories enable row level security;
create policy "Categories public" on public.categories for select to anon, authenticated using (true);
create policy "Admin manage categories" on public.categories for all to authenticated
  using (public.has_role(auth.uid(),'admin')) with check (public.has_role(auth.uid(),'admin'));

create table public.brands (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  slug text not null unique,
  logo_url text,
  description text,
  is_featured boolean not null default false,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);
grant select on public.brands to anon;
grant select, insert, update, delete on public.brands to authenticated;
grant all on public.brands to service_role;
alter table public.brands enable row level security;
create policy "Brands public" on public.brands for select to anon, authenticated using (true);
create policy "Admin manage brands" on public.brands for all to authenticated
  using (public.has_role(auth.uid(),'admin')) with check (public.has_role(auth.uid(),'admin'));

create table public.products (
  id uuid primary key default gen_random_uuid(),
  vendor_id uuid not null references public.vendors(id) on delete cascade,
  category_id uuid references public.categories(id) on delete set null,
  brand_id uuid references public.brands(id) on delete set null,
  name text not null check (char_length(name) between 2 and 200),
  slug text not null unique,
  description text,
  material text,
  care_instructions text,
  gender text not null default 'unisex' check (gender in ('women','men','kids','unisex')),
  occasion text,
  season text,
  price numeric(10,2) not null check (price > 0),
  sale_price numeric(10,2) check (sale_price is null or sale_price > 0),
  video_url text,
  tags text[] not null default '{}',
  status public.product_status not null default 'pending',
  admin_note text,
  is_featured boolean not null default false,
  rating_avg numeric(3,2) not null default 0,
  rating_count integer not null default 0,
  sold_count integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index products_category_idx on public.products(category_id);
create index products_brand_idx on public.products(brand_id);
create index products_vendor_idx on public.products(vendor_id);
create index products_status_idx on public.products(status);
grant select on public.products to anon;
grant select, insert, update, delete on public.products to authenticated;
grant all on public.products to service_role;
alter table public.products enable row level security;
create trigger products_updated before update on public.products for each row execute function public.set_updated_at();

create or replace function public.product_visible(_pid uuid) returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.products p join public.vendors v on v.id = p.vendor_id
    where p.id = _pid and (
      (p.status = 'approved' and v.status = 'approved')
      or v.user_id = auth.uid()
      or public.has_role(auth.uid(),'admin')
    )
  )
$$;
create or replace function public.owns_product(_pid uuid) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.products p join public.vendors v on v.id = p.vendor_id
    where p.id = _pid and v.user_id = auth.uid() and v.status = 'approved')
    or public.has_role(auth.uid(),'admin')
$$;

create policy "Products visible" on public.products for select to anon, authenticated
  using (public.product_visible(id));
create policy "Approved vendor creates products" on public.products for insert to authenticated
  with check ((vendor_id = public.my_vendor_id() and public.is_approved_vendor()) or public.has_role(auth.uid(),'admin'));
create policy "Vendor updates own products" on public.products for update to authenticated
  using ((vendor_id = public.my_vendor_id() and public.is_approved_vendor()) or public.has_role(auth.uid(),'admin'))
  with check ((vendor_id = public.my_vendor_id() and public.is_approved_vendor()) or public.has_role(auth.uid(),'admin'));
create policy "Vendor deletes own products" on public.products for delete to authenticated
  using (vendor_id = public.my_vendor_id() or public.has_role(auth.uid(),'admin'));

create or replace function public.protect_product_fields() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if public.is_trusted() then return new; end if;
  if tg_op = 'INSERT' then
    if new.status <> 'draft' then new.status := 'pending'; end if;
    new.is_featured := false; new.rating_avg := 0; new.rating_count := 0; new.sold_count := 0; new.admin_note := null;
  else
    new.vendor_id := old.vendor_id;
    new.is_featured := old.is_featured;
    new.rating_avg := old.rating_avg; new.rating_count := old.rating_count; new.sold_count := old.sold_count;
    new.admin_note := old.admin_note;
    if new.status <> old.status and new.status not in ('draft','pending') then new.status := old.status; end if;
  end if;
  return new;
end $$;
create trigger products_protect before insert or update on public.products for each row execute function public.protect_product_fields();

create table public.product_images (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null references public.products(id) on delete cascade,
  url text not null,
  alt text,
  sort_order integer not null default 0,
  created_at timestamptz not null default now()
);
create index product_images_pid on public.product_images(product_id);
grant select on public.product_images to anon;
grant select, insert, update, delete on public.product_images to authenticated;
grant all on public.product_images to service_role;
alter table public.product_images enable row level security;
create policy "Images visible" on public.product_images for select to anon, authenticated using (public.product_visible(product_id));
create policy "Vendor manages images" on public.product_images for all to authenticated
  using (public.owns_product(product_id)) with check (public.owns_product(product_id));

create table public.product_variants (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null references public.products(id) on delete cascade,
  size text not null,
  color text not null,
  color_hex text,
  sku text not null unique,
  price_override numeric(10,2) check (price_override is null or price_override > 0),
  created_at timestamptz not null default now(),
  unique (product_id, size, color)
);
create index product_variants_pid on public.product_variants(product_id);
grant select on public.product_variants to anon;
grant select, insert, update, delete on public.product_variants to authenticated;
grant all on public.product_variants to service_role;
alter table public.product_variants enable row level security;
create policy "Variants visible" on public.product_variants for select to anon, authenticated using (public.product_visible(product_id));
create policy "Vendor manages variants" on public.product_variants for all to authenticated
  using (public.owns_product(product_id)) with check (public.owns_product(product_id));

create table public.inventory (
  variant_id uuid primary key references public.product_variants(id) on delete cascade,
  quantity integer not null default 0 check (quantity >= 0),
  low_stock_threshold integer not null default 5,
  updated_at timestamptz not null default now()
);
grant select on public.inventory to anon;
grant select, insert, update on public.inventory to authenticated;
grant all on public.inventory to service_role;
alter table public.inventory enable row level security;
create trigger inventory_updated before update on public.inventory for each row execute function public.set_updated_at();
create or replace function public.variant_product(_vid uuid) returns uuid language sql stable security definer set search_path = public as $$
  select product_id from public.product_variants where id = _vid
$$;
create policy "Inventory visible" on public.inventory for select to anon, authenticated using (public.product_visible(public.variant_product(variant_id)));
create policy "Vendor manages inventory" on public.inventory for insert to authenticated with check (public.owns_product(public.variant_product(variant_id)));
create policy "Vendor updates inventory" on public.inventory for update to authenticated
  using (public.owns_product(public.variant_product(variant_id))) with check (public.owns_product(public.variant_product(variant_id)));

create or replace function public.create_inventory_row() returns trigger language plpgsql security definer set search_path = public as $$
begin insert into public.inventory(variant_id, quantity) values (new.id, 0) on conflict do nothing; return new; end $$;
create trigger variant_inventory after insert on public.product_variants for each row execute function public.create_inventory_row();

-- ========== CART / WISHLIST / ADDRESSES ==========
create table public.carts (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null unique,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
grant select, insert, update, delete on public.carts to authenticated;
grant all on public.carts to service_role;
alter table public.carts enable row level security;
create policy "Own cart" on public.carts for all to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());

create table public.cart_items (
  id uuid primary key default gen_random_uuid(),
  cart_id uuid not null references public.carts(id) on delete cascade,
  product_id uuid not null references public.products(id) on delete cascade,
  variant_id uuid not null references public.product_variants(id) on delete cascade,
  quantity integer not null default 1 check (quantity between 1 and 10),
  created_at timestamptz not null default now(),
  unique (cart_id, variant_id)
);
grant select, insert, update, delete on public.cart_items to authenticated;
grant all on public.cart_items to service_role;
alter table public.cart_items enable row level security;
create or replace function public.owns_cart(_cid uuid) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.carts where id = _cid and user_id = auth.uid())
$$;
create policy "Own cart items" on public.cart_items for all to authenticated using (public.owns_cart(cart_id)) with check (public.owns_cart(cart_id));

create table public.wishlists (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null,
  product_id uuid not null references public.products(id) on delete cascade,
  created_at timestamptz not null default now(),
  unique (user_id, product_id)
);
grant select, insert, delete on public.wishlists to authenticated;
grant all on public.wishlists to service_role;
alter table public.wishlists enable row level security;
create policy "Own wishlist" on public.wishlists for all to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());

create table public.addresses (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null,
  full_name text not null check (char_length(full_name) between 2 and 100),
  phone text not null check (phone ~ '^[0-9+ ]{10,15}$'),
  line1 text not null check (char_length(line1) between 3 and 200),
  line2 text,
  landmark text,
  city text not null,
  state text not null,
  pincode text not null check (pincode ~ '^[0-9]{6}$'),
  address_type text not null default 'home' check (address_type in ('home','work','other')),
  is_default boolean not null default false,
  created_at timestamptz not null default now()
);
grant select, insert, update, delete on public.addresses to authenticated;
grant all on public.addresses to service_role;
alter table public.addresses enable row level security;
create policy "Own addresses" on public.addresses for all to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());

-- ========== COUPONS / GIFT CARDS / LOYALTY ==========
create table public.coupons (
  id uuid primary key default gen_random_uuid(),
  code text not null unique,
  description text,
  discount_type text not null default 'percent' check (discount_type in ('percent','flat')),
  discount_value numeric(10,2) not null check (discount_value > 0),
  min_order numeric(10,2) not null default 0,
  max_discount numeric(10,2),
  starts_at timestamptz,
  expires_at timestamptz,
  usage_limit integer,
  used_count integer not null default 0,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);
grant select on public.coupons to anon;
grant select, insert, update, delete on public.coupons to authenticated;
grant all on public.coupons to service_role;
alter table public.coupons enable row level security;
create policy "Active coupons public" on public.coupons for select to anon, authenticated using (is_active or public.has_role(auth.uid(),'admin'));
create policy "Admin manage coupons" on public.coupons for all to authenticated using (public.has_role(auth.uid(),'admin')) with check (public.has_role(auth.uid(),'admin'));

create table public.gift_cards (
  id uuid primary key default gen_random_uuid(),
  code text not null unique,
  initial_amount numeric(10,2) not null check (initial_amount > 0),
  balance numeric(10,2) not null check (balance >= 0),
  purchaser_id uuid,
  recipient_name text,
  recipient_email text,
  message text,
  is_active boolean not null default true,
  expires_at timestamptz,
  created_at timestamptz not null default now()
);
grant select, insert, update, delete on public.gift_cards to authenticated;
grant all on public.gift_cards to service_role;
alter table public.gift_cards enable row level security;
create policy "Own or admin gift cards" on public.gift_cards for select to authenticated using (purchaser_id = auth.uid() or public.has_role(auth.uid(),'admin'));
create policy "Admin manage gift cards" on public.gift_cards for all to authenticated using (public.has_role(auth.uid(),'admin')) with check (public.has_role(auth.uid(),'admin'));

create table public.loyalty_transactions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null,
  points integer not null,
  reason text not null,
  order_id uuid,
  created_at timestamptz not null default now()
);
grant select on public.loyalty_transactions to authenticated;
grant all on public.loyalty_transactions to service_role;
alter table public.loyalty_transactions enable row level security;
create policy "Own loyalty" on public.loyalty_transactions for select to authenticated using (user_id = auth.uid() or public.has_role(auth.uid(),'admin'));

create table public.referrals (
  id uuid primary key default gen_random_uuid(),
  referrer_id uuid not null,
  referred_id uuid not null unique,
  reward_points integer not null default 0,
  created_at timestamptz not null default now()
);
grant select on public.referrals to authenticated;
grant all on public.referrals to service_role;
alter table public.referrals enable row level security;
create policy "Own referrals" on public.referrals for select to authenticated using (referrer_id = auth.uid() or referred_id = auth.uid() or public.has_role(auth.uid(),'admin'));

-- ========== ORDERS ==========
create table public.orders (
  id uuid primary key default gen_random_uuid(),
  order_number text not null unique,
  user_id uuid not null,
  shipping_address jsonb not null,
  subtotal numeric(10,2) not null,
  discount numeric(10,2) not null default 0,
  shipping_fee numeric(10,2) not null default 0,
  points_redeemed integer not null default 0,
  gift_card_amount numeric(10,2) not null default 0,
  gift_card_code text,
  total numeric(10,2) not null,
  coupon_code text,
  shipping_method text not null default 'standard',
  payment_method text not null check (payment_method in ('cod','razorpay')),
  payment_status public.payment_status not null default 'pending',
  status public.order_status not null default 'pending',
  razorpay_order_id text,
  cancel_reason text,
  cancelled_at timestamptz,
  delivered_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index orders_user_idx on public.orders(user_id);
grant select, update on public.orders to authenticated;
grant all on public.orders to service_role;
alter table public.orders enable row level security;
create trigger orders_updated before update on public.orders for each row execute function public.set_updated_at();

create table public.order_items (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete cascade,
  product_id uuid references public.products(id) on delete set null,
  variant_id uuid references public.product_variants(id) on delete set null,
  vendor_id uuid not null references public.vendors(id),
  product_name text not null,
  brand_name text,
  image_url text,
  size text,
  color text,
  sku text,
  unit_price numeric(10,2) not null,
  quantity integer not null check (quantity > 0),
  line_total numeric(10,2) not null,
  commission_rate numeric(5,2) not null default 0,
  commission_amount numeric(10,2) not null default 0,
  status public.order_status not null default 'pending',
  carrier text,
  tracking_number text,
  shipped_at timestamptz,
  delivered_at timestamptz,
  created_at timestamptz not null default now()
);
create index order_items_order_idx on public.order_items(order_id);
create index order_items_vendor_idx on public.order_items(vendor_id);
grant select, update on public.order_items to authenticated;
grant all on public.order_items to service_role;
alter table public.order_items enable row level security;

create or replace function public.vendor_has_order(_oid uuid) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.order_items oi where oi.order_id = _oid and oi.vendor_id = public.my_vendor_id())
$$;
create or replace function public.owns_order(_oid uuid) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.orders where id = _oid and user_id = auth.uid())
$$;

create policy "Orders read" on public.orders for select to authenticated
  using (user_id = auth.uid() or public.vendor_has_order(id) or public.has_role(auth.uid(),'admin'));
create policy "Admin updates orders" on public.orders for update to authenticated
  using (public.has_role(auth.uid(),'admin')) with check (public.has_role(auth.uid(),'admin'));
create policy "Order items read" on public.order_items for select to authenticated
  using (public.owns_order(order_id) or vendor_id = public.my_vendor_id() or public.has_role(auth.uid(),'admin'));
create policy "Admin updates order items" on public.order_items for update to authenticated
  using (public.has_role(auth.uid(),'admin')) with check (public.has_role(auth.uid(),'admin'));

create table public.payments (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete cascade,
  user_id uuid not null,
  provider text not null,
  provider_order_id text,
  provider_payment_id text,
  method text,
  amount numeric(10,2) not null,
  currency text not null default 'INR',
  status public.payment_status not null default 'pending',
  raw jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
grant select on public.payments to authenticated;
grant all on public.payments to service_role;
alter table public.payments enable row level security;
create trigger payments_updated before update on public.payments for each row execute function public.set_updated_at();
create policy "Own or admin payments" on public.payments for select to authenticated
  using (user_id = auth.uid() or public.has_role(auth.uid(),'admin'));

-- ========== REVIEWS & QUESTIONS ==========
create table public.reviews (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null references public.products(id) on delete cascade,
  user_id uuid not null,
  reviewer_name text,
  rating integer not null check (rating between 1 and 5),
  title text check (title is null or char_length(title) <= 120),
  body text check (body is null or char_length(body) <= 2000),
  is_verified boolean not null default false,
  status text not null default 'approved' check (status in ('pending','approved','rejected')),
  vendor_reply text,
  created_at timestamptz not null default now(),
  unique (product_id, user_id)
);
grant select on public.reviews to anon;
grant select, insert, update, delete on public.reviews to authenticated;
grant all on public.reviews to service_role;
alter table public.reviews enable row level security;
create policy "Approved reviews public" on public.reviews for select to anon, authenticated
  using (status = 'approved' or user_id = auth.uid() or public.owns_product(product_id));
create policy "Customers write reviews" on public.reviews for insert to authenticated with check (user_id = auth.uid());
create policy "Own review update" on public.reviews for update to authenticated
  using (user_id = auth.uid() or public.owns_product(product_id)) with check (user_id = auth.uid() or public.owns_product(product_id));
create policy "Own review delete" on public.reviews for delete to authenticated using (user_id = auth.uid() or public.has_role(auth.uid(),'admin'));

create or replace function public.prepare_review() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    select coalesce(full_name, split_part(email,'@',1), 'Customer') into new.reviewer_name from public.profiles where id = new.user_id;
    new.is_verified := exists (select 1 from public.order_items oi join public.orders o on o.id = oi.order_id
      where o.user_id = new.user_id and oi.product_id = new.product_id and oi.status = 'delivered');
    if not public.is_trusted() then new.status := 'approved'; new.vendor_reply := null; end if;
  elsif not public.is_trusted() then
    if auth.uid() = old.user_id then
      new.vendor_reply := old.vendor_reply; new.status := old.status;
    else
      -- vendor may only reply
      new.rating := old.rating; new.title := old.title; new.body := old.body; new.status := old.status;
    end if;
    new.user_id := old.user_id; new.product_id := old.product_id; new.is_verified := old.is_verified; new.reviewer_name := old.reviewer_name;
  end if;
  return new;
end $$;
create trigger reviews_prepare before insert or update on public.reviews for each row execute function public.prepare_review();

create or replace function public.refresh_product_rating() returns trigger language plpgsql security definer set search_path = public as $$
declare pid uuid := coalesce(new.product_id, old.product_id);
begin
  perform set_config('app.trusted','1',true);
  update public.products p set
    rating_avg = coalesce((select round(avg(rating)::numeric,2) from public.reviews where product_id = pid and status = 'approved'),0),
    rating_count = (select count(*) from public.reviews where product_id = pid and status = 'approved')
  where p.id = pid;
  perform set_config('app.trusted','',true);
  return null;
end $$;
create trigger reviews_rating after insert or update or delete on public.reviews for each row execute function public.refresh_product_rating();

create table public.product_questions (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null references public.products(id) on delete cascade,
  user_id uuid not null,
  asker_name text,
  question text not null check (char_length(question) between 5 and 500),
  answer text check (answer is null or char_length(answer) <= 1000),
  answered_at timestamptz,
  created_at timestamptz not null default now()
);
grant select on public.product_questions to anon;
grant select, insert, update, delete on public.product_questions to authenticated;
grant all on public.product_questions to service_role;
alter table public.product_questions enable row level security;
create policy "Questions public" on public.product_questions for select to anon, authenticated using (true);
create policy "Ask question" on public.product_questions for insert to authenticated with check (user_id = auth.uid());
create policy "Vendor answers" on public.product_questions for update to authenticated
  using (public.owns_product(product_id)) with check (public.owns_product(product_id));
create policy "Delete question" on public.product_questions for delete to authenticated using (user_id = auth.uid() or public.has_role(auth.uid(),'admin'));
create or replace function public.prepare_question() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    select coalesce(full_name, 'Customer') into new.asker_name from public.profiles where id = new.user_id;
    new.answer := null; new.answered_at := null;
  else
    new.question := old.question; new.user_id := old.user_id; new.asker_name := old.asker_name;
    if new.answer is distinct from old.answer then new.answered_at := now(); end if;
  end if;
  return new;
end $$;
create trigger questions_prepare before insert or update on public.product_questions for each row execute function public.prepare_question();

-- ========== RETURNS / REFUNDS / COMMISSIONS / PAYOUTS ==========
create table public.returns (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete cascade,
  order_item_id uuid not null unique references public.order_items(id) on delete cascade,
  user_id uuid not null,
  vendor_id uuid not null references public.vendors(id),
  reason text not null,
  details text,
  status public.return_status not null default 'requested',
  resolution_note text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
grant select on public.returns to authenticated;
grant all on public.returns to service_role;
alter table public.returns enable row level security;
create trigger returns_updated before update on public.returns for each row execute function public.set_updated_at();
create policy "Returns read" on public.returns for select to authenticated
  using (user_id = auth.uid() or vendor_id = public.my_vendor_id() or public.has_role(auth.uid(),'admin'));

create table public.refunds (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete cascade,
  return_id uuid references public.returns(id) on delete set null,
  user_id uuid not null,
  amount numeric(10,2) not null check (amount >= 0),
  method text not null default 'original',
  status public.refund_status not null default 'pending',
  provider_refund_id text,
  note text,
  processed_at timestamptz,
  created_at timestamptz not null default now()
);
grant select, update on public.refunds to authenticated;
grant all on public.refunds to service_role;
alter table public.refunds enable row level security;
create policy "Refunds read" on public.refunds for select to authenticated using (user_id = auth.uid() or public.has_role(auth.uid(),'admin'));
create policy "Admin updates refunds" on public.refunds for update to authenticated using (public.has_role(auth.uid(),'admin')) with check (public.has_role(auth.uid(),'admin'));

create table public.vendor_payouts (
  id uuid primary key default gen_random_uuid(),
  vendor_id uuid not null references public.vendors(id) on delete cascade,
  amount numeric(10,2) not null,
  status public.payout_status not null default 'pending',
  reference text,
  note text,
  period_start timestamptz,
  period_end timestamptz,
  paid_at timestamptz,
  created_at timestamptz not null default now()
);
grant select, update on public.vendor_payouts to authenticated;
grant all on public.vendor_payouts to service_role;
alter table public.vendor_payouts enable row level security;
create policy "Payouts read" on public.vendor_payouts for select to authenticated using (vendor_id = public.my_vendor_id() or public.has_role(auth.uid(),'admin'));
create policy "Admin updates payouts" on public.vendor_payouts for update to authenticated using (public.has_role(auth.uid(),'admin')) with check (public.has_role(auth.uid(),'admin'));

create table public.vendor_commissions (
  id uuid primary key default gen_random_uuid(),
  vendor_id uuid not null references public.vendors(id) on delete cascade,
  order_id uuid not null references public.orders(id) on delete cascade,
  order_item_id uuid not null unique references public.order_items(id) on delete cascade,
  sale_amount numeric(10,2) not null,
  commission_rate numeric(5,2) not null,
  commission_amount numeric(10,2) not null,
  vendor_earning numeric(10,2) not null,
  status text not null default 'pending' check (status in ('pending','eligible','settled','cancelled')),
  payout_id uuid references public.vendor_payouts(id) on delete set null,
  created_at timestamptz not null default now()
);
grant select on public.vendor_commissions to authenticated;
grant all on public.vendor_commissions to service_role;
alter table public.vendor_commissions enable row level security;
create policy "Commissions read" on public.vendor_commissions for select to authenticated using (vendor_id = public.my_vendor_id() or public.has_role(auth.uid(),'admin'));

-- ========== NOTIFICATIONS / CONTENT ==========
create table public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null,
  title text not null,
  body text,
  type text not null default 'system',
  link text,
  is_read boolean not null default false,
  created_at timestamptz not null default now()
);
create index notifications_user_idx on public.notifications(user_id, created_at desc);
grant select, insert, update, delete on public.notifications to authenticated;
grant all on public.notifications to service_role;
alter table public.notifications enable row level security;
create policy "Own notifications" on public.notifications for select to authenticated using (user_id = auth.uid());
create policy "Mark own read" on public.notifications for update to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "Delete own" on public.notifications for delete to authenticated using (user_id = auth.uid());
create policy "Admin sends" on public.notifications for insert to authenticated with check (public.has_role(auth.uid(),'admin'));

create table public.banners (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  subtitle text,
  eyebrow text,
  image_url text not null,
  link_url text,
  cta_label text,
  placement text not null default 'hero' check (placement in ('hero','promo','strip')),
  sort_order integer not null default 0,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);
grant select on public.banners to anon;
grant select, insert, update, delete on public.banners to authenticated;
grant all on public.banners to service_role;
alter table public.banners enable row level security;
create policy "Active banners public" on public.banners for select to anon, authenticated using (is_active or public.has_role(auth.uid(),'admin'));
create policy "Admin manage banners" on public.banners for all to authenticated using (public.has_role(auth.uid(),'admin')) with check (public.has_role(auth.uid(),'admin'));

create table public.faqs (
  id uuid primary key default gen_random_uuid(),
  category text not null default 'General',
  question text not null,
  answer text not null,
  sort_order integer not null default 0
);
grant select on public.faqs to anon;
grant select, insert, update, delete on public.faqs to authenticated;
grant all on public.faqs to service_role;
alter table public.faqs enable row level security;
create policy "FAQs public" on public.faqs for select to anon, authenticated using (true);
create policy "Admin manage faqs" on public.faqs for all to authenticated using (public.has_role(auth.uid(),'admin')) with check (public.has_role(auth.uid(),'admin'));

create table public.site_settings (
  key text primary key,
  value jsonb not null,
  updated_at timestamptz not null default now()
);
grant select on public.site_settings to anon;
grant select, insert, update, delete on public.site_settings to authenticated;
grant all on public.site_settings to service_role;
alter table public.site_settings enable row level security;
create policy "Settings public" on public.site_settings for select to anon, authenticated using (true);
create policy "Admin manage settings" on public.site_settings for all to authenticated using (public.has_role(auth.uid(),'admin')) with check (public.has_role(auth.uid(),'admin'));

create table public.newsletter_subscribers (
  id uuid primary key default gen_random_uuid(),
  email text not null unique check (email ~* '^[^@\s]+@[^@\s]+\.[^@\s]+$' and char_length(email) <= 255),
  created_at timestamptz not null default now()
);
grant insert on public.newsletter_subscribers to anon;
grant select, insert, delete on public.newsletter_subscribers to authenticated;
grant all on public.newsletter_subscribers to service_role;
alter table public.newsletter_subscribers enable row level security;
create policy "Anyone subscribes" on public.newsletter_subscribers for insert to anon, authenticated with check (true);
create policy "Admin reads subscribers" on public.newsletter_subscribers for select to authenticated using (public.has_role(auth.uid(),'admin'));
create policy "Admin deletes subscribers" on public.newsletter_subscribers for delete to authenticated using (public.has_role(auth.uid(),'admin'));

create table public.support_tickets (
  id uuid primary key default gen_random_uuid(),
  user_id uuid,
  name text not null check (char_length(name) between 2 and 100),
  email text not null check (char_length(email) <= 255),
  subject text not null check (char_length(subject) between 3 and 150),
  message text not null check (char_length(message) between 10 and 2000),
  order_number text,
  status text not null default 'open' check (status in ('open','in_progress','resolved')),
  created_at timestamptz not null default now()
);
grant insert on public.support_tickets to anon;
grant select, insert, update on public.support_tickets to authenticated;
grant all on public.support_tickets to service_role;
alter table public.support_tickets enable row level security;
create policy "Anyone opens ticket" on public.support_tickets for insert to anon, authenticated with check (user_id is null or user_id = auth.uid());
create policy "Own or admin tickets" on public.support_tickets for select to authenticated using (user_id = auth.uid() or public.has_role(auth.uid(),'admin'));
create policy "Admin updates tickets" on public.support_tickets for update to authenticated using (public.has_role(auth.uid(),'admin')) with check (public.has_role(auth.uid(),'admin'));

-- ========== HELPERS ==========
create or replace function public.notify(_user uuid, _title text, _body text, _type text, _link text)
returns void language sql security definer set search_path = public as $$
  insert into public.notifications(user_id, title, body, type, link) select _user, _title, _body, _type, _link where _user is not null
$$;
create or replace function public.notify_admins(_title text, _body text, _link text)
returns void language sql security definer set search_path = public as $$
  insert into public.notifications(user_id, title, body, type, link)
  select user_id, _title, _body, 'admin', _link from public.user_roles where role = 'admin'
$$;
revoke execute on function public.notify(uuid,text,text,text,text) from public, anon, authenticated;
revoke execute on function public.notify_admins(text,text,text) from public, anon, authenticated;

-- New user signup
create or replace function public.handle_new_user() returns trigger language plpgsql security definer set search_path = public as $$
declare v_ref text; v_referrer uuid;
begin
  insert into public.profiles(id, full_name, email, avatar_url, referral_code)
  values (new.id, coalesce(new.raw_user_meta_data->>'full_name', new.raw_user_meta_data->>'name'), new.email,
          new.raw_user_meta_data->>'avatar_url', upper(substr(replace(new.id::text,'-',''),1,8)))
  on conflict (id) do nothing;
  insert into public.user_roles(user_id, role) values (new.id, 'customer') on conflict do nothing;
  if exists (select 1 from public.admin_emails where lower(email) = lower(new.email)) then
    insert into public.user_roles(user_id, role) values (new.id, 'admin') on conflict do nothing;
  end if;
  insert into public.notifications(user_id, title, body, type, link)
  values (new.id, 'Welcome to Maison Ivoire', 'Enjoy 10% off your first order with code WELCOME10.', 'promo', '/shop');
  begin
    v_ref := upper(nullif(trim(new.raw_user_meta_data->>'referral_code'), ''));
    if v_ref is not null then
      select id into v_referrer from public.profiles where referral_code = v_ref and id <> new.id;
      if v_referrer is not null then
        update public.profiles set referred_by = v_referrer, loyalty_points = loyalty_points + 100 where id = new.id;
        update public.profiles set loyalty_points = loyalty_points + 200 where id = v_referrer;
        insert into public.referrals(referrer_id, referred_id, reward_points) values (v_referrer, new.id, 200);
        insert into public.loyalty_transactions(user_id, points, reason) values (new.id, 100, 'Referral sign-up bonus'), (v_referrer, 200, 'Friend joined with your referral code');
        insert into public.notifications(user_id, title, body, type, link) values (v_referrer, 'You earned 200 points', 'A friend joined Maison Ivoire with your referral code.', 'loyalty', '/account/rewards');
      end if;
    end if;
  exception when others then
    raise warning 'referral processing failed: %', sqlerrm;
  end;
  return new;
end $$;
create trigger on_auth_user_created after insert on auth.users for each row execute function public.handle_new_user();

-- Vendor status changes
create or replace function public.on_vendor_status_change() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    perform public.notify_admins('New vendor application', new.business_name || ' applied to sell on Maison Ivoire.', '/admin/vendors');
    perform public.notify(new.user_id, 'Application received', 'We are reviewing your store "' || new.business_name || '". You will be notified once approved.', 'vendor', '/vendor');
    return new;
  end if;
  if new.status is distinct from old.status then
    if new.status = 'approved' then
      update public.vendors set approved_at = now() where id = new.id and approved_at is null;
      if new.user_id is not null then
        insert into public.user_roles(user_id, role) values (new.user_id, 'vendor') on conflict do nothing;
      end if;
      perform public.notify(new.user_id, 'Your store is approved', 'Congratulations! You can now list products from your vendor dashboard.', 'vendor', '/vendor');
    elsif new.status = 'rejected' then
      perform public.notify(new.user_id, 'Application not approved', coalesce(new.admin_note, 'Your vendor application was not approved.'), 'vendor', '/vendor');
    elsif new.status = 'docs_requested' then
      perform public.notify(new.user_id, 'Additional documents needed', coalesce(new.admin_note, 'Please upload additional documents to complete verification.'), 'vendor', '/vendor');
    elsif new.status = 'suspended' then
      perform public.notify(new.user_id, 'Store suspended', coalesce(new.admin_note, 'Your store has been suspended. Contact support for details.'), 'vendor', '/vendor');
    elsif new.status = 'pending' and old.status in ('docs_requested','rejected') then
      perform public.notify_admins('Vendor resubmitted', new.business_name || ' resubmitted their application.', '/admin/vendors');
    end if;
  end if;
  return new;
end $$;
create trigger vendors_status_after after insert or update of status on public.vendors for each row execute function public.on_vendor_status_change();

-- Product status changes
create or replace function public.on_product_status_change() returns trigger language plpgsql security definer set search_path = public as $$
declare v_user uuid;
begin
  select user_id into v_user from public.vendors where id = new.vendor_id;
  if tg_op = 'INSERT' then
    if new.status = 'pending' then perform public.notify_admins('Product awaiting approval', new.name, '/admin/products'); end if;
  elsif new.status is distinct from old.status then
    if new.status = 'approved' then perform public.notify(v_user, 'Product approved', new.name || ' is now live.', 'product', '/vendor/products');
    elsif new.status = 'rejected' then perform public.notify(v_user, 'Product rejected', new.name || ': ' || coalesce(new.admin_note,'Please review and resubmit.'), 'product', '/vendor/products');
    elsif new.status = 'pending' then perform public.notify_admins('Product awaiting approval', new.name, '/admin/products');
    end if;
  end if;
  return new;
end $$;
create trigger products_status_after after insert or update of status on public.products for each row execute function public.on_product_status_change();

-- ========== RPC: COUPON PREVIEW ==========
create or replace function public.validate_coupon(p_code text, p_subtotal numeric)
returns json language plpgsql stable security definer set search_path = public as $$
declare c record; d numeric;
begin
  select * into c from public.coupons where upper(code) = upper(trim(p_code)) and is_active
    and (starts_at is null or starts_at <= now()) and (expires_at is null or expires_at > now())
    and (usage_limit is null or used_count < usage_limit);
  if not found then return json_build_object('valid', false, 'message', 'This coupon is invalid or has expired'); end if;
  if p_subtotal < c.min_order then
    return json_build_object('valid', false, 'message', 'Add ₹' || (c.min_order - p_subtotal)::int || ' more to use this coupon');
  end if;
  d := case when c.discount_type = 'percent' then round(p_subtotal * c.discount_value / 100) else c.discount_value end;
  if c.max_discount is not null then d := least(d, c.max_discount); end if;
  d := least(d, p_subtotal);
  return json_build_object('valid', true, 'code', c.code, 'discount', d, 'message', coalesce(c.description, 'Coupon applied'));
end $$;

create or replace function public.check_gift_card(p_code text)
returns json language plpgsql stable security definer set search_path = public as $$
declare g record;
begin
  if auth.uid() is null then raise exception 'Please sign in'; end if;
  select * into g from public.gift_cards where upper(code) = upper(trim(p_code));
  if not found or not g.is_active or (g.expires_at is not null and g.expires_at < now()) then
    return json_build_object('valid', false, 'message', 'Gift card not found or inactive');
  end if;
  return json_build_object('valid', true, 'code', g.code, 'balance', g.balance, 'expires_at', g.expires_at);
end $$;

-- ========== RPC: PLACE ORDER ==========
create or replace function public.place_order(
  p_address_id uuid, p_shipping_method text, p_payment_method text,
  p_coupon_code text default null, p_gift_card_code text default null, p_redeem_points integer default 0)
returns json language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_cart uuid; v_addr record; v_item record; v_coupon record; v_gc record;
  v_subtotal numeric := 0; v_discount numeric := 0; v_shipping numeric := 0; v_total numeric;
  v_points int := 0; v_balance int; v_gc_amount numeric := 0;
  v_order_id uuid; v_order_number text; v_count int := 0; v_price numeric; v_line numeric;
  v_item_id uuid; v_comm numeric; v_vendor_user uuid; v_coupon_code text;
begin
  if v_uid is null then raise exception 'Please sign in to place an order'; end if;
  if p_payment_method not in ('cod','razorpay') then raise exception 'Invalid payment method'; end if;
  if p_shipping_method not in ('standard','express') then raise exception 'Invalid shipping method'; end if;
  select * into v_addr from public.addresses where id = p_address_id and user_id = v_uid;
  if not found then raise exception 'Please choose a delivery address'; end if;
  select id into v_cart from public.carts where user_id = v_uid;
  if v_cart is null then raise exception 'Your bag is empty'; end if;

  perform set_config('app.trusted','1',true);

  for v_item in
    select ci.quantity, pv.id as variant_id, pv.size, pv.color, pv.sku, pv.price_override,
           p.id as product_id, p.name, p.price, p.sale_price, p.status, v.status as vendor_status, inv.quantity as stock
    from public.cart_items ci
    join public.product_variants pv on pv.id = ci.variant_id
    join public.products p on p.id = pv.product_id
    join public.vendors v on v.id = p.vendor_id
    join public.inventory inv on inv.variant_id = pv.id
    where ci.cart_id = v_cart
    for update of inv
  loop
    if v_item.status <> 'approved' or v_item.vendor_status <> 'approved' then
      raise exception '% is no longer available. Please remove it from your bag.', v_item.name;
    end if;
    if v_item.stock < v_item.quantity then
      raise exception 'Only % left of % (size %). Please update your bag.', v_item.stock, v_item.name, v_item.size;
    end if;
    v_price := coalesce(v_item.price_override, v_item.sale_price, v_item.price);
    v_subtotal := v_subtotal + v_price * v_item.quantity;
    v_count := v_count + 1;
  end loop;
  if v_count = 0 then raise exception 'Your bag is empty'; end if;

  if nullif(trim(coalesce(p_coupon_code,'')),'') is not null then
    select * into v_coupon from public.coupons where upper(code) = upper(trim(p_coupon_code)) and is_active
      and (starts_at is null or starts_at <= now()) and (expires_at is null or expires_at > now())
      and (usage_limit is null or used_count < usage_limit) for update;
    if not found then raise exception 'This coupon is invalid or has expired'; end if;
    if v_subtotal < v_coupon.min_order then raise exception 'Minimum order of ₹% required for this coupon', v_coupon.min_order::int; end if;
    v_discount := case when v_coupon.discount_type = 'percent' then round(v_subtotal * v_coupon.discount_value / 100) else v_coupon.discount_value end;
    if v_coupon.max_discount is not null then v_discount := least(v_discount, v_coupon.max_discount); end if;
    v_discount := least(v_discount, v_subtotal);
    v_coupon_code := v_coupon.code;
    update public.coupons set used_count = used_count + 1 where id = v_coupon.id;
  end if;

  v_shipping := case when p_shipping_method = 'express' then 149 when (v_subtotal - v_discount) >= 999 then 0 else 79 end;
  v_total := v_subtotal - v_discount + v_shipping;

  if coalesce(p_redeem_points,0) > 0 then
    select loyalty_points into v_balance from public.profiles where id = v_uid for update;
    v_points := least(p_redeem_points, coalesce(v_balance,0), floor(v_total * 0.2)::int);
    if v_points > 0 then
      v_total := v_total - v_points;
      update public.profiles set loyalty_points = loyalty_points - v_points where id = v_uid;
    end if;
  end if;

  if nullif(trim(coalesce(p_gift_card_code,'')),'') is not null then
    select * into v_gc from public.gift_cards where upper(code) = upper(trim(p_gift_card_code)) and is_active
      and balance > 0 and (expires_at is null or expires_at > now()) for update;
    if not found then raise exception 'Gift card is invalid or has no balance'; end if;
    v_gc_amount := least(v_gc.balance, v_total);
    v_total := v_total - v_gc_amount;
    update public.gift_cards set balance = balance - v_gc_amount where id = v_gc.id;
  end if;

  v_order_number := 'MI' || to_char(now(),'YYMMDD') || lpad(floor(random()*1000000)::int::text, 6, '0');

  insert into public.orders(order_number, user_id, shipping_address, subtotal, discount, shipping_fee, points_redeemed,
    gift_card_amount, gift_card_code, total, coupon_code, shipping_method, payment_method, payment_status, status)
  values (v_order_number, v_uid,
    jsonb_build_object('full_name', v_addr.full_name, 'phone', v_addr.phone, 'line1', v_addr.line1, 'line2', v_addr.line2,
      'landmark', v_addr.landmark, 'city', v_addr.city, 'state', v_addr.state, 'pincode', v_addr.pincode),
    v_subtotal, v_discount, v_shipping, v_points, v_gc_amount, case when v_gc_amount > 0 then v_gc.code end,
    v_total, v_coupon_code, p_shipping_method, p_payment_method,
    case when v_total = 0 then 'paid'::public.payment_status else 'pending'::public.payment_status end,
    case when p_payment_method = 'cod' or v_total = 0 then 'confirmed'::public.order_status else 'pending'::public.order_status end)
  returning id into v_order_id;

  if v_points > 0 then
    insert into public.loyalty_transactions(user_id, points, reason, order_id) values (v_uid, -v_points, 'Redeemed on order ' || v_order_number, v_order_id);
  end if;

  for v_item in
    select ci.quantity, pv.id as variant_id, pv.size, pv.color, pv.sku, pv.price_override,
           p.id as product_id, p.name, p.price, p.sale_price, p.vendor_id, b.name as brand_name, v.commission_rate,
           (select url from public.product_images pi where pi.product_id = p.id order by sort_order limit 1) as image_url
    from public.cart_items ci
    join public.product_variants pv on pv.id = ci.variant_id
    join public.products p on p.id = pv.product_id
    join public.vendors v on v.id = p.vendor_id
    left join public.brands b on b.id = p.brand_id
    where ci.cart_id = v_cart
  loop
    v_price := coalesce(v_item.price_override, v_item.sale_price, v_item.price);
    v_line := v_price * v_item.quantity;
    v_comm := round(v_line * v_item.commission_rate / 100, 2);
    insert into public.order_items(order_id, product_id, variant_id, vendor_id, product_name, brand_name, image_url, size, color, sku,
      unit_price, quantity, line_total, commission_rate, commission_amount, status)
    values (v_order_id, v_item.product_id, v_item.variant_id, v_item.vendor_id, v_item.name, v_item.brand_name, v_item.image_url,
      v_item.size, v_item.color, v_item.sku, v_price, v_item.quantity, v_line, v_item.commission_rate, v_comm,
      case when p_payment_method = 'cod' or v_total = 0 then 'confirmed'::public.order_status else 'pending'::public.order_status end)
    returning id into v_item_id;
    insert into public.vendor_commissions(vendor_id, order_id, order_item_id, sale_amount, commission_rate, commission_amount, vendor_earning)
    values (v_item.vendor_id, v_order_id, v_item_id, v_line, v_item.commission_rate, v_comm, v_line - v_comm);
    update public.inventory set quantity = quantity - v_item.quantity where variant_id = v_item.variant_id;
    update public.products set sold_count = sold_count + v_item.quantity where id = v_item.product_id;
  end loop;

  insert into public.payments(order_id, user_id, provider, amount, status)
  values (v_order_id, v_uid, p_payment_method, v_total, case when v_total = 0 then 'paid'::public.payment_status else 'pending'::public.payment_status end);

  delete from public.cart_items where cart_id = v_cart;

  if p_payment_method = 'cod' or v_total = 0 then
    perform public.notify(v_uid, 'Order placed', 'Your order ' || v_order_number || ' is confirmed.', 'order', '/account/orders/' || v_order_id);
    for v_vendor_user in select distinct ve.user_id from public.order_items oi join public.vendors ve on ve.id = oi.vendor_id where oi.order_id = v_order_id loop
      perform public.notify(v_vendor_user, 'New order received', 'Order ' || v_order_number || ' has items from your store.', 'order', '/vendor/orders');
    end loop;
  end if;

  perform set_config('app.trusted','',true);
  return json_build_object('order_id', v_order_id, 'order_number', v_order_number, 'total', v_total, 'payment_method', p_payment_method);
end $$;

-- Restock helper (internal)
create or replace function public.restock_order_items(_order_id uuid, _only_item uuid default null)
returns void language plpgsql security definer set search_path = public as $$
declare r record;
begin
  for r in select * from public.order_items where order_id = _order_id and (_only_item is null or id = _only_item) loop
    if r.variant_id is not null then
      update public.inventory set quantity = quantity + r.quantity where variant_id = r.variant_id;
    end if;
    if r.product_id is not null then
      update public.products set sold_count = greatest(sold_count - r.quantity, 0) where id = r.product_id;
    end if;
  end loop;
end $$;
revoke execute on function public.restock_order_items(uuid, uuid) from public, anon, authenticated;

-- ========== RPC: CANCEL ORDER ==========
create or replace function public.cancel_order(p_order_id uuid, p_reason text default null)
returns json language plpgsql security definer set search_path = public as $$
declare o record; v_is_admin boolean := public.has_role(auth.uid(),'admin');
begin
  select * into o from public.orders where id = p_order_id for update;
  if not found or (o.user_id <> auth.uid() and not v_is_admin) then raise exception 'Order not found'; end if;
  if o.status not in ('pending','confirmed','processing') then raise exception 'This order can no longer be cancelled'; end if;
  if exists (select 1 from public.order_items where order_id = o.id and status in ('shipped','delivered')) then
    raise exception 'Some items have already shipped and cannot be cancelled';
  end if;
  perform set_config('app.trusted','1',true);
  update public.orders set status = 'cancelled', cancelled_at = now(), cancel_reason = left(p_reason, 300) where id = o.id;
  update public.order_items set status = 'cancelled' where order_id = o.id;
  update public.vendor_commissions set status = 'cancelled' where order_id = o.id;
  perform public.restock_order_items(o.id, null);
  if o.points_redeemed > 0 then
    update public.profiles set loyalty_points = loyalty_points + o.points_redeemed where id = o.user_id;
    insert into public.loyalty_transactions(user_id, points, reason, order_id) values (o.user_id, o.points_redeemed, 'Points returned for cancelled order ' || o.order_number, o.id);
  end if;
  if o.gift_card_amount > 0 then
    update public.gift_cards set balance = balance + o.gift_card_amount where code = o.gift_card_code;
  end if;
  if o.payment_status = 'paid' and o.total > 0 then
    insert into public.refunds(order_id, user_id, amount, note) values (o.id, o.user_id, o.total, 'Order cancelled');
    perform public.notify_admins('Refund pending', 'Order ' || o.order_number || ' was cancelled after payment.', '/admin/refunds');
  elsif o.payment_status = 'pending' then
    update public.payments set status = 'failed' where order_id = o.id and status = 'pending';
  end if;
  perform public.notify(o.user_id, 'Order cancelled', 'Order ' || o.order_number || ' has been cancelled.', 'order', '/account/orders/' || o.id);
  perform set_config('app.trusted','',true);
  return json_build_object('ok', true);
end $$;

-- ========== RPC: RETURN REQUEST ==========
create or replace function public.request_return(p_order_item_id uuid, p_reason text, p_details text default null)
returns json language plpgsql security definer set search_path = public as $$
declare it record; o record; v_id uuid; v_vendor_user uuid;
begin
  if nullif(trim(coalesce(p_reason,'')),'') is null then raise exception 'Please choose a reason'; end if;
  select * into it from public.order_items where id = p_order_item_id;
  if not found then raise exception 'Item not found'; end if;
  select * into o from public.orders where id = it.order_id;
  if o.user_id <> auth.uid() then raise exception 'Item not found'; end if;
  if it.status <> 'delivered' then raise exception 'Only delivered items can be returned'; end if;
  if coalesce(it.delivered_at, o.delivered_at, o.updated_at) < now() - interval '30 days' then raise exception 'The 30-day return window has closed'; end if;
  if exists (select 1 from public.returns where order_item_id = it.id) then raise exception 'A return is already open for this item'; end if;
  insert into public.returns(order_id, order_item_id, user_id, vendor_id, reason, details)
  values (o.id, it.id, o.user_id, it.vendor_id, left(p_reason,150), left(p_details,1000)) returning id into v_id;
  select user_id into v_vendor_user from public.vendors where id = it.vendor_id;
  perform public.notify(v_vendor_user, 'Return requested', it.product_name || ' from order ' || o.order_number, 'return', '/vendor/returns');
  perform public.notify(o.user_id, 'Return requested', 'We received your return request for ' || it.product_name || '.', 'return', '/account/returns');
  return json_build_object('ok', true, 'return_id', v_id);
end $$;

-- ========== RPC: RETURN STATUS (vendor/admin) ==========
create or replace function public.update_return_status(p_return_id uuid, p_status public.return_status, p_note text default null)
returns json language plpgsql security definer set search_path = public as $$
declare r record; it record; v_is_admin boolean := public.has_role(auth.uid(),'admin');
begin
  select * into r from public.returns where id = p_return_id for update;
  if not found or (r.vendor_id <> coalesce(public.my_vendor_id(), '00000000-0000-0000-0000-000000000000'::uuid) and not v_is_admin) then
    raise exception 'Return not found';
  end if;
  if p_status = 'refunded' and not v_is_admin then raise exception 'Only admins can complete refunds'; end if;
  perform set_config('app.trusted','1',true);
  update public.returns set status = p_status, resolution_note = coalesce(left(p_note,500), resolution_note) where id = r.id;
  select * into it from public.order_items where id = r.order_item_id;
  if p_status = 'approved' and r.status = 'requested' then
    insert into public.refunds(order_id, return_id, user_id, amount, note) values (r.order_id, r.id, r.user_id, it.line_total, 'Return approved');
    perform public.notify_admins('Refund pending', 'Return approved for ' || it.product_name, '/admin/refunds');
  end if;
  if p_status = 'picked_up' then
    update public.order_items set status = 'returned' where id = it.id;
    update public.vendor_commissions set status = 'cancelled' where order_item_id = it.id;
    perform public.restock_order_items(r.order_id, it.id);
  end if;
  perform public.notify(r.user_id, 'Return update', it.product_name || ': return ' || replace(p_status::text,'_',' '), 'return', '/account/returns');
  perform set_config('app.trusted','',true);
  return json_build_object('ok', true);
end $$;

-- ========== RPC: VENDOR UPDATES ITEM STATUS ==========
create or replace function public.update_item_status(p_item_id uuid, p_status public.order_status, p_carrier text default null, p_tracking text default null)
returns json language plpgsql security definer set search_path = public as $$
declare it record; o record; v_is_admin boolean := public.has_role(auth.uid(),'admin'); v_all_delivered boolean; v_all_shipped boolean; v_points int;
begin
  select * into it from public.order_items where id = p_item_id for update;
  if not found or (it.vendor_id <> coalesce(public.my_vendor_id(), '00000000-0000-0000-0000-000000000000'::uuid) and not v_is_admin) then
    raise exception 'Order item not found';
  end if;
  if p_status not in ('processing','shipped','delivered') then raise exception 'Invalid status'; end if;
  if it.status in ('cancelled','returned','pending') then raise exception 'This item cannot be updated (status: %)', it.status; end if;
  if p_status = 'shipped' and nullif(trim(coalesce(p_tracking,'')),'') is null then raise exception 'Tracking number is required to mark as shipped'; end if;
  perform set_config('app.trusted','1',true);
  update public.order_items set status = p_status,
    carrier = coalesce(nullif(trim(p_carrier),''), carrier),
    tracking_number = coalesce(nullif(trim(p_tracking),''), tracking_number),
    shipped_at = case when p_status = 'shipped' then now() else shipped_at end,
    delivered_at = case when p_status = 'delivered' then now() else delivered_at end
  where id = it.id;
  if p_status = 'delivered' then
    update public.vendor_commissions set status = 'eligible' where order_item_id = it.id and status = 'pending';
  end if;

  select * into o from public.orders where id = it.order_id for update;
  select bool_and(status in ('delivered','cancelled','returned')), bool_and(status in ('shipped','delivered','cancelled','returned'))
    into v_all_delivered, v_all_shipped from public.order_items where order_id = o.id;
  if v_all_delivered and o.status <> 'delivered' then
    update public.orders set status = 'delivered', delivered_at = now(),
      payment_status = case when payment_method = 'cod' then 'paid' else payment_status end where id = o.id;
    if o.payment_method = 'cod' then update public.payments set status = 'paid' where order_id = o.id; end if;
    v_points := floor(o.total / 100)::int;
    if v_points > 0 then
      update public.profiles set loyalty_points = loyalty_points + v_points where id = o.user_id;
      insert into public.loyalty_transactions(user_id, points, reason, order_id) values (o.user_id, v_points, 'Earned on order ' || o.order_number, o.id);
    end if;
    perform public.notify(o.user_id, 'Order delivered', 'Order ' || o.order_number || ' was delivered. You earned ' || v_points || ' points.', 'order', '/account/orders/' || o.id);
  elsif v_all_shipped and o.status not in ('shipped','delivered') then
    update public.orders set status = 'shipped' where id = o.id;
    perform public.notify(o.user_id, 'Order shipped', 'Order ' || o.order_number || ' is on its way.', 'order', '/account/orders/' || o.id);
  elsif o.status = 'confirmed' then
    update public.orders set status = 'processing' where id = o.id;
  end if;
  if p_status = 'shipped' then
    perform public.notify(o.user_id, 'Item shipped', it.product_name || ' shipped via ' || coalesce(p_carrier,'courier') || ' (' || p_tracking || ')', 'order', '/account/orders/' || o.id);
  end if;
  perform set_config('app.trusted','',true);
  return json_build_object('ok', true);
end $$;

-- ========== RPC: ADMIN PAYOUT ==========
create or replace function public.create_vendor_payout(p_vendor_id uuid)
returns json language plpgsql security definer set search_path = public as $$
declare v_amount numeric; v_id uuid; v_user uuid;
begin
  if not public.has_role(auth.uid(),'admin') then raise exception 'Not authorized'; end if;
  select coalesce(sum(vendor_earning),0) into v_amount from public.vendor_commissions where vendor_id = p_vendor_id and status = 'eligible';
  if v_amount <= 0 then raise exception 'No eligible earnings to pay out'; end if;
  insert into public.vendor_payouts(vendor_id, amount, period_end) values (p_vendor_id, v_amount, now()) returning id into v_id;
  update public.vendor_commissions set status = 'settled', payout_id = v_id where vendor_id = p_vendor_id and status = 'eligible';
  select user_id into v_user from public.vendors where id = p_vendor_id;
  perform public.notify(v_user, 'Payout created', 'A payout of ₹' || v_amount || ' has been scheduled.', 'payout', '/vendor/earnings');
  return json_build_object('ok', true, 'payout_id', v_id, 'amount', v_amount);
end $$;

-- ========== RPC: ADMIN STATS ==========
create or replace function public.admin_stats()
returns json language plpgsql stable security definer set search_path = public as $$
begin
  if not public.has_role(auth.uid(),'admin') then raise exception 'Not authorized'; end if;
  return json_build_object(
    'revenue', (select coalesce(sum(total),0) from public.orders where status not in ('cancelled') and (payment_status = 'paid' or payment_method = 'cod')),
    'customers', (select count(*) from public.user_roles where role = 'customer'),
    'vendors', (select count(*) from public.vendors where status = 'approved'),
    'products', (select count(*) from public.products),
    'orders', (select count(*) from public.orders),
    'pending_vendors', (select count(*) from public.vendors where status = 'pending'),
    'pending_products', (select count(*) from public.products where status = 'pending'),
    'pending_refunds', (select count(*) from public.refunds where status = 'pending'),
    'commission', (select coalesce(sum(commission_amount),0) from public.vendor_commissions where status <> 'cancelled'),
    'daily', (select coalesce(json_agg(d order by d.day), '[]'::json) from (
       select to_char(g.day,'YYYY-MM-DD') as day,
         coalesce((select sum(total) from public.orders o where o.created_at::date = g.day and o.status <> 'cancelled'),0) as revenue,
         (select count(*) from public.orders o where o.created_at::date = g.day) as orders
       from generate_series(current_date - 29, current_date, interval '1 day') as g(day)) d),
    'by_status', (select coalesce(json_object_agg(status, c), '{}'::json) from (select status, count(*) c from public.orders group by status) s)
  );
end $$;

create or replace function public.admin_list_customers()
returns table(id uuid, full_name text, email text, phone text, loyalty_points int, created_at timestamptz, order_count bigint, total_spent numeric)
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.has_role(auth.uid(),'admin') then raise exception 'Not authorized'; end if;
  return query select p.id, p.full_name, p.email, p.phone, p.loyalty_points, p.created_at,
    (select count(*) from public.orders o where o.user_id = p.id),
    (select coalesce(sum(o.total),0) from public.orders o where o.user_id = p.id and o.status <> 'cancelled')
  from public.profiles p order by p.created_at desc;
end $$;

create or replace function public.admin_adjust_points(p_user uuid, p_points int, p_reason text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.has_role(auth.uid(),'admin') then raise exception 'Not authorized'; end if;
  update public.profiles set loyalty_points = greatest(loyalty_points + p_points, 0) where id = p_user;
  insert into public.loyalty_transactions(user_id, points, reason) values (p_user, p_points, coalesce(p_reason,'Adjusted by admin'));
end $$;

grant execute on function public.has_role(uuid, public.app_role) to anon, authenticated;
grant execute on function public.my_vendor_id() to anon, authenticated;
grant execute on function public.is_approved_vendor() to anon, authenticated;
grant execute on function public.product_visible(uuid) to anon, authenticated;
grant execute on function public.owns_product(uuid) to anon, authenticated;
grant execute on function public.variant_product(uuid) to anon, authenticated;
grant execute on function public.validate_coupon(text, numeric) to anon, authenticated;
grant execute on function public.check_gift_card(text) to authenticated;
grant execute on function public.place_order(uuid, text, text, text, text, integer) to authenticated;
grant execute on function public.cancel_order(uuid, text) to authenticated;
grant execute on function public.request_return(uuid, text, text) to authenticated;
grant execute on function public.update_return_status(uuid, public.return_status, text) to authenticated;
grant execute on function public.update_item_status(uuid, public.order_status, text, text) to authenticated;
grant execute on function public.create_vendor_payout(uuid) to authenticated;
grant execute on function public.admin_stats() to authenticated;
grant execute on function public.admin_list_customers() to authenticated;
grant execute on function public.admin_adjust_points(uuid, int, text) to authenticated;
revoke execute on function public.place_order(uuid, text, text, text, text, integer) from anon;
revoke execute on function public.cancel_order(uuid, text) from anon;
revoke execute on function public.request_return(uuid, text, text) from anon;
revoke execute on function public.update_return_status(uuid, public.return_status, text) from anon;
revoke execute on function public.update_item_status(uuid, public.order_status, text, text) from anon;
revoke execute on function public.create_vendor_payout(uuid) from anon;
revoke execute on function public.admin_stats() from anon;
revoke execute on function public.admin_list_customers() from anon;
revoke execute on function public.admin_adjust_points(uuid, int, text) from anon;
revoke execute on function public.check_gift_card(text) from anon;
