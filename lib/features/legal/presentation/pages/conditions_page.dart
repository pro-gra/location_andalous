import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/theme/app_theme.dart';

/// A text in French, English and Arabic.
class _L {
  const _L(this.fr, this.en, this.ar);
  final String fr;
  final String en;
  final String ar;
  String of(String lang) => lang == 'en' ? en : lang == 'ar' ? ar : fr;
}

class _Section {
  const _Section(this.title, this.points);
  final _L title;
  final List<_L> points;
}

const _eyebrow = _L('CONDITIONS ET RESPONSABILITÉS', 'TERMS AND RESPONSIBILITIES', 'الشروط والمسؤوليات');
const _headline = _L('Louez en toute clarté', 'Rent with full clarity', 'استأجر بكل وضوح');
const _intro = _L(
  'Voici les règles qui encadrent chaque location chez AUTO LOCATION ANDALOUSS. Elles reprennent les mentions de notre contrat de location.',
  'These are the rules that apply to every rental at AUTO LOCATION ANDALOUSS. They follow the wording of our rental contract.',
  'هذه هي القواعد التي تحكم كل عملية كراء لدى AUTO LOCATION ANDALOUSS، وهي مستمدة من بنود عقد الكراء الخاص بنا.',
);
const _pageTitle = _L('Conditions de location', 'Rental conditions', 'شروط الكراء');
const _questionTitle = _L('Une question ?', 'A question?', 'هل لديك سؤال؟');

const _sections = [
  _Section(_L('1. Réservation', '1. Booking', '1. الحجز'), [
    _L('La demande se fait sur le site : choisissez vos dates et heures, puis une voiture disponible, et remplissez le formulaire.',
        'Requests are made on the website: choose your dates and times, then an available car, and fill in the form.',
        'يتم تقديم الطلب عبر الموقع: اختر التواريخ والساعات، ثم سيارة متوفرة، واملأ الاستمارة.'),
    _L('Votre demande est ensuite confirmée par notre équipe. La location n’est définitive qu’après cette confirmation et la signature du contrat de location.',
        'Our team then confirms your request. The rental is only final after this confirmation and the signature of the rental contract.',
        'يقوم فريقنا بعد ذلك بتأكيد طلبك. لا يصبح الكراء نهائياً إلا بعد هذا التأكيد وتوقيع عقد الكراء.'),
    _L('Une demande en attente réserve la voiture pendant 24 heures ; sans confirmation, la voiture est de nouveau proposée à d’autres clients.',
        'A pending request holds the car for 24 hours; without confirmation, the car is offered to other customers again.',
        'الطلب قيد الانتظار يحجز السيارة لمدة 24 ساعة؛ وبدون تأكيد تُعرض السيارة من جديد على زبناء آخرين.'),
  ]),
  _Section(_L('2. Documents à présenter', '2. Documents required', '2. الوثائق المطلوبة'), [
    _L('Une pièce d’identité valide : CIN (ou passeport pour les non-résidents).',
        'A valid ID: CIN (or passport for non-residents).',
        'وثيقة هوية سارية: البطاقة الوطنية (أو جواز السفر لغير المقيمين).'),
    _L('Un permis de conduire valide.', 'A valid driving licence.', 'رخصة سياقة سارية.'),
    _L('Les numéros de ces documents sont demandés dans le formulaire afin de préparer le contrat à l’avance. Les originaux sont à présenter à la remise des clés.',
        'The numbers of these documents are requested in the form so the contract can be prepared in advance. The originals must be shown when the keys are handed over.',
        'نطلب أرقام هذه الوثائق في الاستمارة لتحضير العقد مسبقاً. يجب إبراز الأصول عند تسليم المفاتيح.'),
  ]),
  _Section(_L('3. Horaires, retour et retard', '3. Hours, return and delays', '3. المواعيد والإرجاع والتأخر'), [
    _L('La prise en charge a lieu entre 8h00 et 22h00.', 'Pick-up takes place between 8:00 and 22:00.', 'يتم الاستلام بين الساعة 8:00 و22:00.'),
    _L('Le véhicule doit être restitué au plus tard à 19h00 le jour du retour.', 'The vehicle must be returned by 19:00 at the latest on the return day.', 'يجب إرجاع السيارة في موعد أقصاه الساعة 19:00 يوم الإرجاع.'),
    _L('En cas de retard de restitution après 19h00, une pénalité de 200 MAD est appliquée, comme indiqué sur le contrat.',
        'If the vehicle is returned after 19:00, a penalty of 200 MAD applies, as stated on the contract.',
        'في حالة تأخر الإرجاع بعد الساعة 19:00 تُطبق غرامة قدرها 200 درهم كما هو مذكور في العقد.'),
    _L('Après chaque retour, la voiture est préparée et redevient disponible 2 heures plus tard.',
        'After each return, the car is prepared and becomes available again 2 hours later.',
        'بعد كل إرجاع يتم تجهيز السيارة وتصبح متاحة من جديد بعد ساعتين.'),
  ]),
  _Section(_L('4. Livraison', '4. Delivery', '4. التوصيل'), [
    _L('La livraison est gratuite à Mohammedia uniquement.', 'Delivery is free in Mohammedia only.', 'التوصيل مجاني في المحمدية فقط.'),
    _L('Pour tout autre lieu (y compris l’aéroport Mohammed V), contactez-nous : des frais peuvent s’appliquer selon la distance.',
        'For any other place (including Mohammed V Airport), contact us: fees may apply depending on distance.',
        'لأي مكان آخر (بما في ذلك مطار محمد الخامس) تواصل معنا: قد تُطبق رسوم حسب المسافة.'),
  ]),
  _Section(_L('5. Responsabilité du conducteur', '5. Driver responsibility', '5. مسؤولية السائق'), [
    _L('Le conducteur est responsable du véhicule en cas d’accident.', 'The driver is responsible for the vehicle in case of an accident.', 'السائق مسؤول عن السيارة في حالة وقوع حادث.'),
    _L('Seuls le locataire et l’autre conducteur déclaré sur le contrat sont autorisés à conduire.',
        'Only the renter and the additional driver named on the contract may drive.',
        'لا يحق بالسياقة إلا للمستأجر والسائق الآخر المصرح به في العقد.'),
    _L('Le véhicule doit être utilisé avec soin et conformément au code de la route.',
        'The vehicle must be used with care and in accordance with traffic laws.',
        'يجب استعمال السيارة بعناية ووفقاً لقانون السير.'),
  ]),
  _Section(_L('6. Droits de l’agence', '6. Agency rights', '6. حقوق الوكالة'), [
    _L('La société se réserve le plein droit de récupérer le véhicule à tout moment, sans justification ni indemnité, conformément au contrat de location.',
        'The company reserves the full right to recover the vehicle at any time, without justification or compensation, in accordance with the rental contract.',
        'تحتفظ الشركة بالحق الكامل في استرجاع السيارة في أي وقت، دون تبرير أو تعويض، وفقاً لعقد الكراء.'),
  ]),
  _Section(_L('7. Tarifs', '7. Prices', '7. الأسعار'), [
    _L('Les tarifs démarrent à partir de 200 MAD par jour selon le modèle. Le prix affiché au moment de la demande est celui qui sert de base au contrat.',
        'Prices start from 200 MAD per day depending on the model. The price shown when you make the request is the basis of the contract.',
        'تبدأ الأسعار من 200 درهم لليوم حسب الطراز. السعر المعروض وقت الطلب هو أساس العقد.'),
    _L('Pour toute autre condition (caution, kilométrage, assurance), contactez-nous avant de réserver : nous vous répondons précisément.',
        'For any other condition (deposit, mileage, insurance), contact us before booking: we will answer you precisely.',
        'لأي شرط آخر (الضمانة، عدد الكيلومترات، التأمين) تواصل معنا قبل الحجز وسنجيبك بدقة.'),
  ]),
  _Section(_L('8. Vos données personnelles', '8. Your personal data', '8. بياناتك الشخصية'), [
    _L('Nous collectons votre nom, téléphone, CIN, numéro de permis et les informations nécessaires au contrat, uniquement pour traiter votre location.',
        'We collect your name, phone, ID number, licence number and the information needed for the contract, only to process your rental.',
        'نجمع اسمك وهاتفك ورقم بطاقتك ورقم رخصتك والمعلومات اللازمة للعقد، فقط لمعالجة كرائك.'),
    _L('Ces informations ne sont accessibles qu’à l’équipe de l’agence et ne sont pas vendues à des tiers.',
        'This information is only accessible to the agency team and is never sold to third parties.',
        'لا يطّلع على هذه المعلومات إلا فريق الوكالة ولا تُباع لأي طرف ثالث.'),
    _L('Pour consulter ou faire supprimer vos données, contactez l’agence aux numéros indiqués ci-dessous.',
        'To view or delete your data, contact the agency on the numbers below.',
        'للاطلاع على بياناتك أو حذفها، تواصل مع الوكالة على الأرقام أدناه.'),
  ]),
];

/// Rental conditions, written from the agency's own contract, in FR / EN / AR.
class ConditionsPage extends StatefulWidget {
  const ConditionsPage({super.key, this.initialLang});

  final String? initialLang;

  @override
  State<ConditionsPage> createState() => _ConditionsPageState();
}

class _ConditionsPageState extends State<ConditionsPage> {
  late String _lang = const ['fr', 'en', 'ar'].contains(widget.initialLang) ? widget.initialLang! : 'fr';

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 640;
    return Directionality(
      textDirection: _lang == 'ar' ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: AppColors.cream,
        appBar: AppBar(
          backgroundColor: AppColors.cream,
          foregroundColor: AppColors.forestDeep,
          elevation: 0,
          leading: IconButton(icon: const Icon(Icons.arrow_back_rounded), onPressed: () => context.canPop() ? context.pop() : context.go('/')),
          title: Text(_pageTitle.of(_lang), style: const TextStyle(fontWeight: FontWeight.w800)),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 12, left: 12),
              child: SegmentedButton<String>(
                showSelectedIcon: false,
                style: const ButtonStyle(visualDensity: VisualDensity.compact),
                segments: const [
                  ButtonSegment(value: 'fr', label: Text('FR')),
                  ButtonSegment(value: 'en', label: Text('EN')),
                  ButtonSegment(value: 'ar', label: Text('عربي')),
                ],
                selected: {_lang},
                onSelectionChanged: (v) => setState(() => _lang = v.first),
              ),
            ),
          ],
        ),
        body: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(compact ? 16 : 20, 8, compact ? 16 : 20, 48),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 820),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_eyebrow.of(_lang), style: const TextStyle(color: AppColors.brassDeep, fontSize: 11, letterSpacing: 2, fontWeight: FontWeight.w900)),
                const SizedBox(height: 10),
                Text(_headline.of(_lang), style: TextStyle(color: AppColors.forestDeep, fontSize: compact ? 28 : 34, fontWeight: FontWeight.w900, letterSpacing: -1)),
                const SizedBox(height: 10),
                Text(_intro.of(_lang), style: const TextStyle(color: AppColors.muted, height: 1.6)),
                const SizedBox(height: 26),
                for (final section in _sections)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 14),
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: AppColors.hairline)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(section.title.of(_lang), style: const TextStyle(color: AppColors.forestDeep, fontSize: 16, fontWeight: FontWeight.w900)),
                      const SizedBox(height: 10),
                      for (final point in section.points)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 7),
                          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            const Padding(padding: EdgeInsetsDirectional.only(top: 6, end: 10), child: Icon(Icons.circle, size: 6, color: AppColors.brass)),
                            Expanded(child: Text(point.of(_lang), style: const TextStyle(color: AppColors.ink, height: 1.6, fontSize: 13.5))),
                          ]),
                        ),
                    ]),
                  ),
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(color: AppColors.forestDeep, borderRadius: BorderRadius.circular(18)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(_questionTitle.of(_lang), style: const TextStyle(color: Color(0xFFE0C58F), fontWeight: FontWeight.w900, fontSize: 16)),
                    const SizedBox(height: 8),
                    const Directionality(
                      textDirection: TextDirection.ltr,
                      child: Text('LT PROJET ANDALOUSS GH3 IMM6 MAGASIN 2, Mohammedia\nGSM : 07 03 188 777 / 07 03 188 877\nRC : 32761 · ICE : 003231574000069 · IF : 53619903',
                          style: TextStyle(color: Colors.white70, height: 1.6, fontSize: 13)),
                    ),
                  ]),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
