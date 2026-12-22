/// A small rule-based assistant. It only states facts the agency has confirmed;
/// anything else is handed to the human team.
class BotReply {
  const BotReply(this.text, {this.escalate = false});
  final String text;

  /// True when the question needs a human: the chat then offers to ask the team.
  final bool escalate;
}

String _norm(String s) {
  const from = 'àâäáãçéèêëíìîïñóòôöõúùûüýÿ';
  const to = 'aaaaaceeeeiiiinooooouuuuyy';
  var out = s.toLowerCase();
  for (var i = 0; i < from.length; i++) {
    out = out.replaceAll(from[i], to[i]);
  }
  return out;
}

bool _has(String q, List<String> words) => words.any(q.contains);

BotReply answerQuestion(String raw, {required bool english}) {
  final q = _norm(raw);
  String t(String fr, String en) => english ? en : fr;

  if (_has(q, ['merci', 'thanks', 'thank you'])) {
    return BotReply(t('Avec plaisir ! N’hésitez pas si vous avez d’autres questions.', 'You are welcome! Ask me anything else.'));
  }
  if (_has(q, ['bonjour', 'salut', 'salam', 'hello', 'hi ', 'bonsoir']) && q.length < 25) {
    return BotReply(t('Bonjour et bienvenue chez Auto Location Andalouss ! Comment puis-je vous aider ?', 'Hello and welcome to Auto Location Andalouss! How can I help?'));
  }
  // Serious topics go to the team: nothing here is invented.
  if (_has(q, ['assurance', 'insurance', 'caution', 'deposit', 'kilometr', 'mileage', 'annul', 'cancel', 'rembours', 'refund', 'panne', 'breakdown', 'amende', 'fine', 'litige', 'reclamation', 'complaint'])) {
    return BotReply(
      t('C’est une question importante : je préfère que notre équipe vous réponde précisément.', 'This is an important question: I would rather have our team answer you precisely.'),
      escalate: true,
    );
  }
  if (_has(q, ['couleur', 'color', 'colour', 'noir', 'noire', 'black', 'gris', 'grise', 'grey', 'gray'])) {
    return BotReply(
      t(
        'Les photos du site sont illustratives et montrent le modèle en noir. La couleur du véhicule réellement attribué n’est pas suivie sur le site. Pour la confirmer, appelez directement le propriétaire ou l’agence avant de réserver.',
        'The website photos are illustrative and show the model in black. The actual assigned vehicle colour is not tracked on the website. Please call the owner or agency directly to confirm the colour before booking.',
      ),
      escalate: true,
    );
  }
  if (_has(q, ['accident'])) {
    return BotReply(
      t('Selon notre contrat, le conducteur est responsable du véhicule en cas d’accident. Pour un cas précis, notre équipe peut vous répondre.', 'Under our contract the driver is responsible for the vehicle in case of an accident. For a specific case our team can help.'),
      escalate: true,
    );
  }
  if (_has(q, ['prix', 'tarif', 'combien', 'cout', 'price', 'cost', 'how much', 'cher'])) {
    return BotReply(t('Nos tarifs démarrent à partir de 200 MAD par jour selon le modèle. Choisissez vos dates sur la page d’accueil pour voir les voitures libres et leur prix.', 'Prices start from 200 MAD per day depending on the model. Pick your dates on the home page to see the free cars and their price.'));
  }
  if (_has(q, ['document', 'cin', 'permis', 'passeport', 'passport', 'licence', 'license', 'papier', 'id card'])) {
    return BotReply(t('Il faut une pièce d’identité (CIN ou passeport) et un permis de conduire valides. Vous renseignez vos numéros dans le formulaire de demande pour que nous préparions le contrat.', 'You need a valid ID (CIN or passport) and a driving licence. You enter their numbers in the request form so we can prepare the contract.'));
  }
  if (_has(q, ['horaire', 'heure', 'ouvert', 'open', 'retour', 'return', 'tard', 'retard', 'late', 'penalite', 'penalty', 'hours'])) {
    return BotReply(t('Prise en charge de 8h à 22h. Le retour se fait au plus tard à 19h : en cas de retard après 19h, une pénalité de 200 MAD s’applique. Une voiture redevient disponible 2 heures après le retour précédent.', 'Pick-up is from 8:00 to 22:00. Return is by 19:00 at the latest: a 200 MAD penalty applies after 19:00. A car is available again 2 hours after the previous return.'));
  }
  if (_has(q, ['adresse', 'ou etes', 'localisation', 'agence', 'address', 'where', 'location de', 'mohammedia'])) {
    return BotReply(t('Notre agence : GH3 IMM6 Magasin 2, Mohammedia, Maroc.', 'Our agency: GH3 IMM6 Magasin 2, Mohammedia, Morocco.'));
  }
  if (_has(q, ['livraison', 'livrer', 'deliver'])) {
    return BotReply(t('Vous choisissez le lieu de livraison dans le formulaire de demande, puis notre équipe confirme les détails avec vous.', 'You choose the delivery place in the request form, then our team confirms the details with you.'));
  }
  if (_has(q, ['dispo', 'available', 'libre'])) {
    return BotReply(t('Choisissez vos dates et vos heures sur la page d’accueil : le site affiche uniquement les voitures réellement libres sur cette période.', 'Choose your dates and times on the home page: the site only shows the cars that are really free for that period.'));
  }
  if (_has(q, ['reserv', 'book', 'comment louer', 'how to', 'louer', 'rent'])) {
    return BotReply(t('1) Choisissez vos dates et heures. 2) Cliquez sur une voiture disponible. 3) Remplissez le formulaire avec votre CIN. 4) Notre équipe confirme votre demande et prépare le contrat.', '1) Choose your dates and times. 2) Click an available car. 3) Fill in the form with your ID. 4) Our team confirms your request and prepares the contract.'));
  }
  if (_has(q, ['contact', 'telephone', 'tel', 'phone', 'whatsapp', 'numero', 'appeler', 'call'])) {
    return BotReply(t('Vous pouvez nous joindre au 07 03 188 777 ou 07 03 188 877. Vous pouvez aussi écrire à notre équipe ici.', 'You can reach us on 07 03 188 777 or 07 03 188 877. You can also write to our team here.'), escalate: true);
  }
  return BotReply(
    t('Je n’ai pas de réponse précise à cette question. Voulez-vous la poser à notre équipe ?', 'I do not have a precise answer to that. Would you like to ask our team?'),
    escalate: true,
  );
}
