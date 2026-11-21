# Proposition séparée : application des promotions au montant des nouvelles réservations

**Statut : proposition uniquement — ne pas exécuter.** Aucun changement à `create_confirmed_reservation` n'est inclus dans la migration du tableau de bord.

## Constat

Le frontend appelle actuellement `create_confirmed_reservation`. Le code identifié calcule le total à partir de `rooms.price_xof × nuits`. Une promotion enregistrée dans `room_promotions` ne peut donc pas réduire sans risque un prix affiché ou un montant côté navigateur : la valeur faisant foi doit être calculée et enregistrée par PostgreSQL.

## Delta à autoriser

Après autorisation explicite, préparer une migration distincte qui remplace uniquement le corps de la fonction de création de réservation, à partir de sa définition réellement déployée et vérifiée par le préflight. Préserver à l'identique sa signature, ses contrôles, ses verrous, sa confirmation, ses erreurs, les vérifications de disponibilité et toutes les règles anti-chevauchement. Ne toucher ni aux fonctions de disponibilité, ni aux triggers, ni aux contraintes.

Dans le corps ainsi préservé, après que les dates et la chambre ont été validées :

1. sélectionner la promotion active associée à la chambre (ou, si cette règle est validée, une promotion globale), valable sur **toutes les nuits** du séjour ;
2. utiliser la même ligne et les mêmes dates que l'interface, sans se fier à un pourcentage fourni par le client ;
3. calculer le tarif et le total avec un arrondi explicite et cohérent avec le type monétaire XOF ;
4. enregistrer dans la réservation le total réduit, et renvoyer ce même tarif et ce même total à l'appelant ;
5. ne jamais mettre à jour les lignes déjà réservées.

La règle de cumul / priorité lorsque plusieurs promotions se chevauchent doit être confirmée avant cette implémentation. La migration d'administration préparée privilégie la promotion spécifique à la chambre puis le plus fort pourcentage, mais ce choix ne doit pas devenir une règle tarifaire de réservation sans accord.

## Vérifications exigées avant livraison

- comparer la définition et la signature réellement déployées à la copie source ;
- tester dates inclusives et séjour chevauchant le début ou la fin d'une offre ;
- contrôler l'arrondi et vérifier qu'aucun prix d'interface ne diffère du montant retourné ;
- conserver des tests d'indisponibilité et de chevauchement inchangés ;
- vérifier qu'aucune réservation existante n'est mise à jour.

Jusqu'à cette autorisation et ces vérifications, le site public n'affiche que le tarif normal. Les promotions peuvent être gérées dans l'administration mais ne doivent pas être présentées au public comme une réduction applicable.
