-- =====================================================================
-- PRODEVIS — champs du profil entreprise (facultatifs)
-- À exécuter dans Supabase > SQL Editor
-- =====================================================================
alter table public.profiles
  add column if not exists responsable text,
  add column if not exists metier text,
  add column if not exists adresse text,
  add column if not exists whatsapp text,
  add column if not exists ninea text,
  add column if not exists rccm text,
  add column if not exists slogan text;

-- L'artisan peut modifier ces champs (jamais son rôle ni son abonnement)
grant update (responsable, metier, adresse, whatsapp, ninea, rccm, slogan)
  on public.profiles to authenticated;
