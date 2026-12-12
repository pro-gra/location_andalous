import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/theme/app_theme.dart';

class _Section {
  const _Section(this.title, this.points);
  final String title;
  final List<String> points;
}

const _sections = [
  _Section('1. Réservation', [
    'La demande se fait sur le site : choisissez vos dates et heures, puis une voiture disponible, et remplissez le formulaire.',
    'Votre demande est ensuite confirmée par notre équipe. La location n’est définitive qu’après cette confirmation et la signature du contrat de location.',
    'Une demande en attente réserve la voiture pendant 24 heures ; sans confirmation, la voiture est de nouveau proposée à d’autres clients.',
  ]),
  _Section('2. Documents à présenter', [
    'Une pièce d’identité valide : CIN (ou passeport pour les non-résidents).',
    'Un permis de conduire valide.',
    'Les numéros de ces documents sont demandés dans le formulaire afin de préparer le contrat à l’avance. Les originaux sont à présenter à la remise des clés.',
  ]),
  _Section('3. Horaires, retour et retard', [
    'La prise en charge a lieu entre 8h00 et 22h00.',
    'Le véhicule doit être restitué au plus tard à 19h00 le jour du retour.',
    'En cas de retard de restitution après 19h00, une pénalité de 200 MAD est appliquée, comme indiqué sur le contrat.',
    'Après chaque retour, la voiture est préparée et redevient disponible 2 heures plus tard.',
  ]),
  _Section('4. Responsabilité du conducteur', [
    'Le conducteur est responsable du véhicule en cas d’accident.',
    'Seuls le locataire et l’autre conducteur déclaré sur le contrat sont autorisés à conduire.',
    'Le véhicule doit être utilisé avec soin et conformément au code de la route.',
  ]),
  _Section('5. Droits de l’agence', [
    'La société se réserve le plein droit de récupérer le véhicule à tout moment, sans justification ni indemnité, conformément au contrat de location.',
  ]),
  _Section('6. Tarifs', [
    'Les tarifs démarrent à partir de 200 MAD par jour selon le modèle. Le prix affiché au moment de la demande est celui qui sert de base au contrat.',
    'Pour toute autre condition (caution, kilométrage, assurance), contactez-nous avant de réserver : nous vous répondons précisément.',
  ]),
  _Section('7. Vos données personnelles', [
    'Nous collectons votre nom, téléphone, CIN, numéro de permis et les informations nécessaires au contrat, uniquement pour traiter votre location.',
    'Ces informations ne sont accessibles qu’à l’équipe de l’agence et ne sont pas vendues à des tiers.',
    'Pour consulter ou faire supprimer vos données, contactez l’agence aux numéros indiqués ci-dessous.',
  ]),
];

/// Rental conditions, written from the agency's own contract.
class ConditionsPage extends StatelessWidget {
  const ConditionsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.cream,
      appBar: AppBar(
        backgroundColor: AppColors.cream,
        foregroundColor: AppColors.forestDeep,
        elevation: 0,
        leading: IconButton(icon: const Icon(Icons.arrow_back_rounded), onPressed: () => context.canPop() ? context.pop() : context.go('/')),
        title: const Text('Conditions de location', style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 48),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('CONDITIONS ET RESPONSABILITÉS', style: TextStyle(color: AppColors.brassDeep, fontSize: 11, letterSpacing: 2, fontWeight: FontWeight.w900)),
              const SizedBox(height: 10),
              const Text('Louez en toute clarté', style: TextStyle(color: AppColors.forestDeep, fontSize: 34, fontWeight: FontWeight.w900, letterSpacing: -1)),
              const SizedBox(height: 10),
              const Text(
                'Voici les règles qui encadrent chaque location chez AUTO LOCATION ANDALOUSS. Elles reprennent les mentions de notre contrat de location.',
                style: TextStyle(color: AppColors.muted, height: 1.6),
              ),
              const SizedBox(height: 26),
              for (final section in _sections)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 14),
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: AppColors.hairline)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(section.title, style: const TextStyle(color: AppColors.forestDeep, fontSize: 16, fontWeight: FontWeight.w900)),
                    const SizedBox(height: 10),
                    for (final point in section.points)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 7),
                        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          const Padding(padding: EdgeInsets.only(top: 6, right: 10), child: Icon(Icons.circle, size: 6, color: AppColors.brass)),
                          Expanded(child: Text(point, style: const TextStyle(color: AppColors.ink, height: 1.55, fontSize: 13.5))),
                        ]),
                      ),
                  ]),
                ),
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(color: AppColors.forestDeep, borderRadius: BorderRadius.circular(18)),
                child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Une question ?', style: TextStyle(color: Color(0xFFE0C58F), fontWeight: FontWeight.w900, fontSize: 16)),
                  SizedBox(height: 8),
                  Text('LT PROJET ANDALOUSS GH3 IMM6 MAGASIN 2, Mohammedia\nGSM : 07 03 188 777 / 07 03 188 877\nRC : 32761 · ICE : 003231574000069 · IF : 53619903',
                      style: TextStyle(color: Colors.white70, height: 1.6, fontSize: 13)),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
