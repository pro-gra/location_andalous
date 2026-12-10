import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../fleet/data/initial_fleet.dart';

class WebsiteContentSection extends StatefulWidget {
  const WebsiteContentSection({super.key});
  @override
  State<WebsiteContentSection> createState()=>_WebsiteContentSectionState();
}
class _WebsiteContentSectionState extends State<WebsiteContentSection>{
  final _picker=ImagePicker();
  final Map<String,TextEditingController> _fields={};
  bool _loading=true,_saving=false,_services=true,_steps=true,_showcase=true,_delivery=true,_faq=true,_trust=true;
  String _heroUrl='';
  String? _pendingHeroUrl;
  final Map<String, String> _carUrls = {};
  final Map<String, String> _pendingCarUrls = {};
  static const _labels=<String,String>{
    'heroTitleFr':'Titre principal · Français','heroTitleEn':'Hero title · English','heroTitleAr':'العنوان الرئيسي · العربية',
    'heroSubtitleFr':'Sous-titre · Français','heroSubtitleEn':'Subtitle · English','heroSubtitleAr':'العنوان الفرعي · العربية',
    'servicesTitleFr':'Titre des services','servicesSubtitleFr':'Description des services',
    'showcaseTitleFr':'Titre de la galerie Maroc','showcaseSubtitleFr':'Description de la galerie',
    'trustTitleFr':'Titre de la section confiance','footerAddress':'Adresse de l’agence','footerPhone':'Téléphone','footerHours':'Horaires',
  };
  @override void initState(){super.initState();for(final k in _labels.keys){_fields[k]=TextEditingController();}_load();}
  @override void dispose(){for(final c in _fields.values){c.dispose();}super.dispose();}
  void _toast(String s,[bool error=false])=>ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(s),backgroundColor:error?const Color(0xFF9F3028):AppColors.forestDeep));
  Future<void> _load()async{
    try{
      final d=(await FirebaseFirestore.instance.collection('siteContent').doc('home').get()).data()??{};
      for(final k in _labels.keys){_fields[k]!.text=d[k]?.toString()??'';}
      _heroUrl=d['heroImageUrl']?.toString()??'';
      for (final model in initialCarModels) {
        final modelDoc = await FirebaseFirestore.instance.collection('carModels').doc(model.id).get();
        final data = modelDoc.data() ?? {};
        final urls = data['imageUrls'];
        if (urls is List && urls.isNotEmpty) _carUrls[model.id] = urls.first.toString();
      }
      _services=d['showServices']!=false;_steps=d['showHowItWorks']!=false;_showcase=d['showShowcase']!=false;
      _delivery=d['showDelivery']!=false;_faq=d['showFaq']!=false;_trust=d['showTrust']!=false;
    }catch(e){if(mounted)_toast('Chargement impossible : $e',true);}
    if(mounted)setState(()=>_loading=false);
  }
  Future<String?> _upload(String folder)async{
    try{
      final file=await _picker.pickImage(source:ImageSource.gallery,imageQuality:88,maxWidth:2600);
      if(file==null)return null;
      final Uint8List bytes=await file.readAsBytes();
      final ext=file.name.contains('.')?file.name.split('.').last.toLowerCase():'jpg';
      final mime=ext=='png'?'image/png':ext=='webp'?'image/webp':'image/jpeg';
      final ref=FirebaseStorage.instance.ref().child('$folder/${DateTime.now().millisecondsSinceEpoch}.$ext');
      final result=await ref.putData(bytes,SettableMetadata(contentType:mime));
      return result.ref.getDownloadURL();
    }catch(e){if(mounted)_toast('Téléversement impossible : $e',true);return null;}
  }
  Future<void> _heroUpload() async {
    final url = await _upload('site-media/home/hero');
    if (url != null && mounted) {
      setState(() => _pendingHeroUrl = url);
      _toast('Aperçu prêt. Enregistrez pour publier la nouvelle photo.');
    }
  }

  Future<void> _carUpload(String id) async {
    final url = await _upload('site-media/cars/$id');
    if (url != null && mounted) {
      setState(() => _pendingCarUrls[id] = url);
      _toast('Aperçu prêt. Enregistrez pour publier la nouvelle photo.');
    }
  }
  Future<void> _save()async{
    setState(()=>_saving=true);
    try{
      await FirebaseFirestore.instance.collection('siteContent').doc('home').set({
        for(final e in _fields.entries)e.key:e.value.text.trim(),
        'heroImageUrl':_pendingHeroUrl ?? _heroUrl,'showServices':_services,'showHowItWorks':_steps,'showShowcase':_showcase,
        'showDelivery':_delivery,'showFaq':_faq,'showTrust':_trust,'updatedAt':FieldValue.serverTimestamp(),
      },SetOptions(merge:true));
      for (final entry in _pendingCarUrls.entries) {
        await FirebaseFirestore.instance.collection('carModels').doc(entry.key).set({
          'imageUrls': [entry.value],
          'isPublished': true,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge:true));
      }
      if (mounted) {
        setState(() {
          if (_pendingHeroUrl != null) _heroUrl = _pendingHeroUrl!;
          _pendingHeroUrl = null;
          _carUrls.addAll(_pendingCarUrls);
          _pendingCarUrls.clear();
        });
        _toast('Modifications enregistrées et publiées.');
      }
    }catch(e){if(mounted)_toast('Enregistrement impossible : $e',true);}
    if(mounted)setState(()=>_saving=false);
  }
  Widget _imagePreview(String label, String url) => Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    Text(label,style:const TextStyle(color:AppColors.muted,fontSize:10,fontWeight:FontWeight.w800)),
    const SizedBox(height:6),
    ClipRRect(borderRadius:BorderRadius.circular(10),child:Container(height:116,width:double.infinity,color:AppColors.canvas,child:url.isEmpty?const Center(child:Text('Aucune photo',style:TextStyle(color:AppColors.muted,fontSize:10))):Image.network(url,fit:BoxFit.cover,errorBuilder:(_,__,___)=>const Center(child:Text('Image indisponible',style:TextStyle(color:AppColors.muted,fontSize:10)))))),
  ]);
  Widget _field(String key,{int lines=1})=>Padding(padding:const EdgeInsets.only(bottom:12),child:TextField(controller:_fields[key],maxLines:lines,decoration:InputDecoration(labelText:_labels[key],alignLabelWithHint:lines>1)));
  Widget _panel(String title,String subtitle,Widget child)=>Container(width:double.infinity,margin:const EdgeInsets.only(bottom:16),padding:const EdgeInsets.all(20),decoration:BoxDecoration(color:Colors.white,borderRadius:BorderRadius.circular(18),border:Border.all(color:AppColors.border)),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(title,style:const TextStyle(color:AppColors.forestDeep,fontSize:15,fontWeight:FontWeight.w900)),const SizedBox(height:5),Text(subtitle,style:const TextStyle(color:AppColors.muted,fontSize:11,height:1.5)),const SizedBox(height:16),child]));
  Widget _toggle(String label,bool value,ValueChanged<bool> onChanged)=>SwitchListTile.adaptive(contentPadding:EdgeInsets.zero,title:Text(label,style:const TextStyle(color:AppColors.ink,fontWeight:FontWeight.w700,fontSize:12)),value:value,activeThumbColor:AppColors.green,onChanged:onChanged);
  @override Widget build(BuildContext context){
    if(_loading)return const Center(child:Padding(padding:EdgeInsets.all(50),child:CircularProgressIndicator()));
    return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      const Text('Gestion du site web',style:TextStyle(color:AppColors.ink,fontSize:25,fontWeight:FontWeight.w900)),
      const SizedBox(height:6),
      const Text('Modifiez les textes, les photos et les sections affichées aux clients. Les changements sont synchronisés avec la page publique.',style:TextStyle(color:AppColors.muted,fontSize:12,height:1.6)),
      const SizedBox(height:20),
      _panel('Photo principale','La photo actuelle reste en ligne tant que vous ne publiez pas la nouvelle.',Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Row(children:[Expanded(child:_imagePreview('Photo actuelle',_heroUrl)),const SizedBox(width:12),Expanded(child:_imagePreview('Nouvel aperçu',_pendingHeroUrl ?? _heroUrl))]),
        const SizedBox(height:12),
        OutlinedButton.icon(onPressed:_heroUpload,icon:const Icon(Icons.photo_library_outlined),label:const Text('Choisir une nouvelle photo')),
      ])),
      _panel('Textes de la page d’accueil','Titres principaux en français, anglais et arabe, ainsi que les principaux titres des sections.',Column(children:[
        _field('heroTitleFr',lines:2),_field('heroTitleEn',lines:2),_field('heroTitleAr',lines:2),
        _field('heroSubtitleFr',lines:2),_field('heroSubtitleEn',lines:2),_field('heroSubtitleAr',lines:2),
        _field('servicesTitleFr'),_field('servicesSubtitleFr',lines:2),_field('showcaseTitleFr',lines:2),_field('showcaseSubtitleFr',lines:2),_field('trustTitleFr'),
      ])),
      _panel('Photos des véhicules','Comparez la photo en ligne avec votre nouvelle photo. Rien ne change sur le site avant publication.',Column(children:[
        for(final model in initialCarModels) Padding(padding:const EdgeInsets.only(bottom:18),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(model.name,style:const TextStyle(color:AppColors.ink,fontWeight:FontWeight.w900,fontSize:13)),
          const SizedBox(height:9),
          Row(children:[Expanded(child:_imagePreview('Actuelle',_carUrls[model.id] ?? '')),const SizedBox(width:12),Expanded(child:_imagePreview('Nouvelle',_pendingCarUrls[model.id] ?? _carUrls[model.id] ?? ''))]),
          const SizedBox(height:8),
          OutlinedButton.icon(onPressed:()=>_carUpload(model.id),icon:const Icon(Icons.photo_library_outlined,size:16),label:const Text('Choisir une photo')),
          const Divider(),
        ])),
      ])),
      _panel('Sections visibles','Masquez temporairement une section sans la supprimer.',Column(children:[
        _toggle('Services de livraison',_services,(v)=>setState(()=>_services=v)),_toggle('Comment ça marche',_steps,(v)=>setState(()=>_steps=v)),
        _toggle('Découvrir le Maroc',_showcase,(v)=>setState(()=>_showcase=v)),_toggle('Zone de livraison',_delivery,(v)=>setState(()=>_delivery=v)),
        _toggle('Questions fréquentes',_faq,(v)=>setState(()=>_faq=v)),_toggle('Engagements Andalous',_trust,(v)=>setState(()=>_trust=v)),
      ])),
      _panel('Coordonnées','Informations affichées dans le pied de page.',Column(children:[_field('footerAddress'),_field('footerPhone'),_field('footerHours')])),
      Row(mainAxisAlignment:MainAxisAlignment.end,children:[
        if (_pendingHeroUrl != null || _pendingCarUrls.isNotEmpty)
          TextButton(onPressed:_saving?null:()=>setState((){_pendingHeroUrl=null;_pendingCarUrls.clear();}),child:const Text('Annuler les changements')),
        const SizedBox(width:8),
        FilledButton.icon(onPressed:_saving?null:_save,icon:_saving?const SizedBox(width:16,height:16,child:CircularProgressIndicator(strokeWidth:2,color:Colors.white)):const Icon(Icons.save_outlined),label:Text(_saving?'Enregistrement…':'Enregistrer et publier'),style:FilledButton.styleFrom(backgroundColor:AppColors.forestDeep,foregroundColor:Colors.white,padding:const EdgeInsets.symmetric(horizontal:22,vertical:17))),
      ]),
    ]);
  }
}
