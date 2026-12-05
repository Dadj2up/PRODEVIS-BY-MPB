PRODEVIS
Application de devis professionnels pour artisans, avec abonnement mensuel (Gratuit / Pro) payable par mobile money (Wave, Orange Money, Free Money), et un tableau de bord administrateur.
Statut : prototype. L'application fonctionne encore avec les données du navigateur et les paiements sont simulés. Elle n'est pas encore branchée sur Supabase.
Structure du dépôt
prodevis/
├── index.html            Application artisan (abonnements, devis, PDF, partage)
├── admin/
│   └── index.html        Tableau de bord administrateur
├── supabase/
│   └── schema.sql        Schéma de base, sécurité (RLS) et fonctions admin
└── README.md
Fonctionnalités
Application artisan
Création de devis en plusieurs étapes (client, chantier, matériaux, main-d'œuvre, conditions).
Export PDF, impression, partage WhatsApp et e-mail.
Plan Gratuit : 5 devis finalisés par mois. Plan Pro : 5 000 F CFA par mois, devis illimités.
Rappel 3 jours avant l'échéance, accès maintenu 3 jours après, puis retour au plan Gratuit.
Administration
Vue d'ensemble : artisans, Pro actifs, périodes de grâce, échéances proches, revenu mensuel.
Gestion des artisans : prolonger d'un mois, repasser en Gratuit, suspendre ou réactiver.
Validation des paiements mobile money, une seule fois par référence.
Prérequis
Un compte GitHub (hébergement du code et du site).
Un compte Supabase (base de données, authentification).
Un navigateur récent.
Installation
1. Base de données Supabase
Crée un projet dans Supabase et note son Project URL et sa clé anon public (Project Settings > API).
Ouvre SQL Editor, colle le contenu de supabase/schema.sql et exécute-le.
Crée ton compte dans l'application (ou via Authentication > Users).
Donne le rôle administrateur à ton compte :
update public.profiles set role = 'admin' where email = 'vous@exemple.com';
Dans Authentication > URL Configuration, renseigne l'adresse du site (Site URL et Redirect URLs), par exemple https://TON-PSEUDO.github.io/prodevis/.
2. Configuration de l'administration
Dans admin/index.html, remplace les valeurs suivantes :
const SUPABASE_URL = 'https://VOTRE-PROJET.supabase.co';
const SUPABASE_ANON_KEY = 'VOTRE_CLE_ANON';
La clé anon peut être publique. Ne mets jamais la clé service_role dans ce dépôt.
3. Publication sur GitHub Pages
Crée un dépôt prodevis (de préférence public, car GitHub Pages est gratuit uniquement sur les dépôts publics).
Ajoute les fichiers en respectant la structure ci-dessus.
Va dans Settings > Pages, choisis Deploy from a branch, branche main, dossier / (root).
Le site est disponible à https://TON-PSEUDO.github.io/prodevis/ et l'administration à https://TON-PSEUDO.github.io/prodevis/admin/.
Lancer en local
Aucune installation n'est nécessaire. Ouvre index.html dans un navigateur, ou lance un serveur local simple :
python3 -m http.server 8000
Puis ouvre http://localhost:8000.
Passage en production : étapes restantes
Ces points doivent être réalisés avant d'accueillir de vrais clients.
Brancher l'application sur Supabase : inscription et connexion réelles, lecture de l'abonnement et des devis depuis la base, quota vérifié côté serveur.
Créer le backend de paiement (Supabase Edge Function ou serveur) qui crée les demandes chez l'agrégateur (Wave, Orange Money) et reçoit les webhooks de confirmation. Le navigateur ne doit jamais valider un paiement seul.
Retirer les éléments de démonstration : le bloc BillingAPI de index.html (simulation) et le libellé « Sécurisé » de la page d'accueil tant que les paiements ne sont pas réels.
Conditions d'utilisation et politique de confidentialité : obligatoires pour traiter les données des artisans et de leurs clients.
Sauvegardes : vérifie que les sauvegardes automatiques de Supabase sont activées selon ton offre.
Sécurité
Les règles RLS de Supabase protègent les données : un artisan ne voit que ses propres lignes, seul un administrateur voit tout.
Un artisan ne peut pas modifier son rôle ni son abonnement depuis le navigateur.
Ne committe jamais de clé service_role, de mot de passe ou de jeton de paiement.
Sur un dépôt public, tout le code est visible. Si la logique métier doit rester privée, utilise un dépôt privé.
Modèle d'abonnement
Plan	Prix	Devis	Accès
Gratuit	0 F CFA	5 finalisés par mois	PDF, partage
Pro	5 000 F CFA / mois	Illimité	PDF, partage
Le paiement est mensuel et confirmé par l'utilisateur sur son téléphone : il n'y a pas de prélèvement automatique. Une grâce de 3 jours s'applique après l'échéance.
Le prix est défini à deux endroits : PLANS dans index.html, et la fonction admin_kpis dans supabase/schema.sql. Si tu le modifies, mets les deux à jour.
Licence
À définir par le propriétaire du projet.
