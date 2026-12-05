-- =====================================================================
-- PRODEVIS — schéma Supabase (abonnements + administration)
-- À exécuter une fois dans : Supabase > SQL Editor
-- =====================================================================

-- ---------- Tables ----------
create table if not exists public.profiles (
  id              uuid primary key references auth.users(id) on delete cascade,
  email           text,
  nom_entreprise  text,
  telephone       text,
  role            text not null default 'artisan' check (role in ('artisan','admin')),
  created_at      timestamptz not null default now()
);

create table if not exists public.abonnements (
  user_id              uuid primary key references public.profiles(id) on delete cascade,
  plan                 text not null default 'gratuit' check (plan in ('gratuit','pro')),
  echeance             date,
  dernier_paiement_ref text,
  suspendu             boolean not null default false,
  updated_at           timestamptz not null default now()
);

create table if not exists public.paiements (
  ref           text primary key,
  user_id       uuid not null references public.profiles(id) on delete cascade,
  montant       integer not null,
  mode          text not null check (mode in ('wave','om','fm')),
  statut        text not null default 'en_attente' check (statut in ('en_attente','confirme','echec')),
  created_at    timestamptz not null default now(),
  confirmed_at  timestamptz
);

-- ---------- Création automatique du profil à l'inscription ----------
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id, email, nom_entreprise, telephone)
  values (new.id, new.email, new.raw_user_meta_data->>'nom_entreprise', new.phone);
  insert into public.abonnements (user_id) values (new.id);
  return new;
end $$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- ---------- Rôle administrateur ----------
create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.profiles where id = auth.uid() and role = 'admin');
$$;

-- ---------- Sécurité : Row Level Security ----------
alter table public.profiles    enable row level security;
alter table public.abonnements enable row level security;
alter table public.paiements   enable row level security;

-- Profils : chacun lit le sien, l'admin lit tout.
create policy "profil lecture" on public.profiles
  for select using (id = auth.uid() or public.is_admin());

-- Le client ne peut modifier que son nom et son téléphone, jamais son rôle.
revoke update on public.profiles from authenticated;
grant  update (nom_entreprise, telephone) on public.profiles to authenticated;
create policy "profil mise à jour propre" on public.profiles
  for update using (id = auth.uid()) with check (id = auth.uid());

-- Abonnements et paiements : lecture seulement (propre ligne ou admin).
-- Aucune écriture côté client : elle passe par les fonctions ci-dessous
-- ou par le webhook de l'agrégateur (clé service_role, côté serveur).
create policy "abonnement lecture" on public.abonnements
  for select using (user_id = auth.uid() or public.is_admin());
create policy "paiement lecture" on public.paiements
  for select using (user_id = auth.uid() or public.is_admin());

-- ---------- Fonctions d'administration ----------
-- Toutes vérifient is_admin() ; exécutables uniquement par un utilisateur connecté.

create or replace function public.admin_kpis()
returns json language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'accès refusé'; end if;
  return json_build_object(
    'artisans',     (select count(*) from profiles where role = 'artisan'),
    'pro_actifs',   (select count(*) from abonnements where plan = 'pro' and not suspendu
                       and echeance >= current_date - 3),
    'en_grace',     (select count(*) from abonnements where plan = 'pro' and not suspendu
                       and echeance < current_date and echeance >= current_date - 3),
    'expirent_7j',  (select count(*) from abonnements where plan = 'pro' and not suspendu
                       and echeance between current_date and current_date + 7),
    -- Revenu mensuel récurrent : 5 000 F CFA par abonné Pro actif (à garder aligné avec l'app)
    'mrr_fcfa',     (select count(*) * 5000 from abonnements where plan = 'pro' and not suspendu
                       and echeance >= current_date - 3),
    'paiements_en_attente', (select count(*) from paiements where statut = 'en_attente')
  );
end $$;

create or replace function public.admin_list_users()
returns table (
  id uuid, email text, nom_entreprise text, telephone text, role text,
  plan text, echeance date, suspendu boolean, created_at timestamptz
)
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'accès refusé'; end if;
  return query
    select p.id, p.email, p.nom_entreprise, p.telephone, p.role,
           a.plan, a.echeance, a.suspendu, p.created_at
    from public.profiles p
    left join public.abonnements a on a.user_id = p.id
    order by p.created_at desc;
end $$;

-- Ajoute des mois à l'échéance (passe en Pro si besoin).
create or replace function public.admin_prolonger(p_user uuid, p_mois int)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'accès refusé'; end if;
  if p_mois < 1 or p_mois > 24 then raise exception 'durée invalide'; end if;
  update public.abonnements
     set plan = 'pro',
         echeance = greatest(coalesce(echeance, current_date), current_date) + make_interval(months => p_mois),
         updated_at = now()
   where user_id = p_user;
end $$;

-- Retour au plan Gratuit.
create or replace function public.admin_passer_gratuit(p_user uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'accès refusé'; end if;
  update public.abonnements set plan = 'gratuit', echeance = null, updated_at = now()
   where user_id = p_user;
end $$;

-- Suspendre ou réactiver un compte.
create or replace function public.admin_suspendre(p_user uuid, p_suspendu boolean)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'accès refusé'; end if;
  update public.abonnements set suspendu = p_suspendu, updated_at = now()
   where user_id = p_user;
end $$;

-- Valider un paiement mobile money reçu (rapprochement manuel).
-- Ne traite qu'une seule fois une référence donnée.
create or replace function public.admin_confirmer_paiement(p_ref text)
returns void language plpgsql security definer set search_path = public as $$
declare v public.paiements;
begin
  if not public.is_admin() then raise exception 'accès refusé'; end if;
  select * into v from public.paiements where ref = p_ref for update;
  if not found then raise exception 'référence inconnue'; end if;
  if v.statut <> 'en_attente' then raise exception 'paiement déjà traité (%)', v.statut; end if;

  update public.paiements set statut = 'confirme', confirmed_at = now() where ref = p_ref;
  update public.abonnements
     set plan = 'pro',
         echeance = greatest(coalesce(echeance, current_date), current_date) + interval '1 month',
         dernier_paiement_ref = p_ref,
         updated_at = now()
   where user_id = v.user_id;
end $$;

-- Seuls les utilisateurs connectés peuvent appeler les fonctions admin.
revoke execute on function public.admin_kpis()                from public, anon;
revoke execute on function public.admin_list_users()          from public, anon;
revoke execute on function public.admin_prolonger(uuid, int)  from public, anon;
revoke execute on function public.admin_passer_gratuit(uuid) from public, anon;
revoke execute on function public.admin_suspendre(uuid, boolean) from public, anon;
revoke execute on function public.admin_confirmer_paiement(text) from public, anon;
grant  execute on function public.admin_kpis()                to authenticated;
grant  execute on function public.admin_list_users()          to authenticated;
grant  execute on function public.admin_prolonger(uuid, int)  to authenticated;
grant  execute on function public.admin_passer_gratuit(uuid) to authenticated;
grant  execute on function public.admin_suspendre(uuid, boolean) to authenticated;
grant  execute on function public.admin_confirmer_paiement(text) to authenticated;

-- =====================================================================
-- Premier administrateur : après avoir créé votre compte dans l'appli,
-- exécutez (en remplaçant l'email) :
--   update public.profiles set role = 'admin' where email = 'vous@exemple.com';
-- =====================================================================
