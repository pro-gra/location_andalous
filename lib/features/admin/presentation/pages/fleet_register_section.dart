import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import '../../../../app/theme/app_theme.dart';
import 'admin_error_box.dart';

class FleetRegisterSection extends StatefulWidget {
  const FleetRegisterSection({super.key});
  @override
  State<FleetRegisterSection> createState()=>_FleetRegisterSectionState();
}
class _FleetRegisterSectionState extends State<FleetRegisterSection>{
  final fn=FirebaseFunctions.instanceFor(region:'europe-west1');
  bool loading=true; Object? error; String query=''; String filter='all';
  List<Map<String,dynamic>> vehicles=[];
  final fields=<String,String>{
    'vin':'N° châssis (VIN)','engineNumber':'N° moteur','year':'Année','firstRegistrationDate':'Première mise en circulation','color':'Couleur','fuel':'Carburant','transmission':'Boîte','powerFiscal':'Puissance fiscale',
    'currentMileage':'Kilométrage actuel','purchaseDate':'Date d’achat','purchasePriceMad':'Prix d’achat MAD',
    'insuranceProvider':'Compagnie assurance','insuranceAgencyContact':'Contact assureur','insurancePolicyNumber':'N° police assurance','insuranceStartDate':'Début assurance',
    'insuranceExpiry':'Expiration assurance','technicalInspectionExpiry':'Expiration visite technique',
    'vignetteExpiry':'Expiration vignette','registrationCardNumber':'N° carte grise',
    'lastServiceDate':'Dernière révision','lastOilChangeDate':'Dernière vidange','lastOilChangeMileage':'Kilométrage dernière vidange','nextServiceDate':'Prochaine révision','nextServiceMileage':'Révision à (km)',
    'tireCondition':'État des pneus','batteryDate':'Date batterie','parkingLocation':'Emplacement','notes':'Notes',
  };
  @override void initState(){super.initState();load();}
  List<Map<String,dynamic>> list(dynamic v)=>[for(final e in (v as List? ?? const []))Map<String,dynamic>.from(e as Map)];
  Future<void> load()async{setState(()=>loading=true);try{final r=await fn.httpsCallable('listAdminVehicleRegister').call();if(!mounted)return;setState(() { vehicles=list((r.data as Map)['vehicles']); loading=false; error=null; });}catch(e){if(!mounted)return;setState(() { error=e; loading=false; });}}
  String val(Map v,String k)=>(v[k]??'').toString();
  bool expired(Object? v){final d=DateTime.tryParse((v??'').toString());return d!=null&&d.isBefore(DateTime.now());}
  String fmt(DateTime d)=>d.year.toString().padLeft(4,'0')+'-'+d.month.toString().padLeft(2,'0')+'-'+d.day.toString().padLeft(2,'0');
  Future<void> edit(Map<String,dynamic> v)async{
    final c={for(final e in fields.entries)e.key:TextEditingController(text:val(v,e.key))};
    var status=val(v,'status').isEmpty?'available':val(v,'status');
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,sd)=>AlertDialog(
      title:Text('Dossier véhicule - '+val(v,'registrationNumber')),
      content:SizedBox(width:620,child:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        DropdownButtonFormField<String>(value:status,decoration:const InputDecoration(labelText:'État'),items:const[
          DropdownMenuItem(value:'available',child:Text('Disponible')),DropdownMenuItem(value:'maintenance',child:Text('Maintenance')),DropdownMenuItem(value:'unavailable',child:Text('Indisponible'))],
          onChanged:(x){if(x!=null)sd(()=>status=x);}),
        for(final e in fields.entries)Padding(padding:const EdgeInsets.only(top:8),child:TextField(controller:c[e.key],
          keyboardType:['year','currentMileage','nextServiceMileage','purchasePriceMad'].contains(e.key)?TextInputType.number:TextInputType.text,
          maxLines:e.key=='notes'?3:1,decoration:InputDecoration(labelText:e.value))),
        if ((v['serviceHistory'] as List? ?? const []).isNotEmpty) ...[
          const Divider(height: 24),
          const Align(alignment: Alignment.centerLeft, child: Text('HISTORIQUE DES ENTRETIENS', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 11))),
          for (final h in (v['serviceHistory'] as List).take(20))
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.build_circle_outlined, size: 18),
              title: Text((h['description'] ?? 'Intervention').toString(), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
              subtitle: Text((h['serviceDate'] ?? '').toString() + ' · ' + (h['mileage'] ?? '—').toString() + ' km'),
              trailing: Text(((h['costMad'] as num?) ?? 0).toStringAsFixed(2) + ' MAD', style: const TextStyle(fontSize: 10)),
            ),
        ],
      ]))),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Annuler')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Enregistrer'))],
    )));
    if(ok==true){try{
      final data=<String,dynamic>{'vehicleId':v['id'],'status':status};
      for(final e in c.entries){
        final s=e.value.text.trim();
        if(['year','currentMileage','nextServiceMileage','lastOilChangeMileage','powerFiscal'].contains(e.key)){
          if(s.isNotEmpty)data[e.key]=int.tryParse(s);
        } else if(e.key=='purchasePriceMad'){
          data[e.key]=s.isEmpty?null:double.tryParse(s);
        } else {
          data[e.key]=s;
        }
      }
      final response = await fn.httpsCallable('updateVehicleRegister').call(data);
      final result = Map<String, dynamic>.from(response.data as Map);
      if (result['success'] != true || result['vehicle'] is! Map) {
        throw StateError('Le serveur n’a pas confirmé la mise à jour du véhicule.');
      }
      final saved = Map<String, dynamic>.from(result['vehicle'] as Map);
      if (mounted) {
        setState(() {
          final index = vehicles.indexWhere((item) => item['id'] == saved['id']);
          if (index >= 0) vehicles[index] = saved;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Fiche véhicule mise à jour avec succès.')),
        );
      }
      await load();
    }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Erreur : '+e.toString())));}}
    for(final x in c.values){x.dispose();}
  }
  Future<void> service(Map<String,dynamic> v)async{
    final desc=TextEditingController();final cost=TextEditingController();final km=TextEditingController(text:val(v,'currentMileage'));DateTime date=DateTime.now();
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,sd)=>AlertDialog(
      title:Text('Ajouter une intervention - '+val(v,'registrationNumber')),
      content:SizedBox(width:420,child:Column(mainAxisSize:MainAxisSize.min,children:[
        TextField(controller:desc,decoration:const InputDecoration(labelText:'Réparation / entretien')),
        TextField(controller:cost,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Coût MAD')),
        TextField(controller:km,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Kilométrage')),
        TextButton(onPressed:()async{final d=await showDatePicker(context:ctx,initialDate:date,firstDate:DateTime(2000),lastDate:DateTime.now().add(const Duration(days:365)));if(d!=null)sd(()=>date=d);},child:Text('Date : '+fmt(date))),
      ])),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Annuler')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Ajouter'))],
    )));
    if(ok==true&&desc.text.trim().isNotEmpty){try{await fn.httpsCallable('addVehicleServiceRecord').call({'vehicleId':v['id'],'description':desc.text.trim(),'costMad':double.tryParse(cost.text)??0,'mileage':int.tryParse(km.text),'serviceDate':fmt(date)});await load();}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}}
    desc.dispose();cost.dispose();km.dispose();
  }
  @override Widget build(BuildContext context){
    if(loading)return const Center(child:CircularProgressIndicator());
    if(error!=null)return AdminErrorBox(error:error,onRetry:load,title:'Registre du parc indisponible');
    final q=query.toLowerCase();final alertCount=vehicles.where((v)=>expired(v['insuranceExpiry'])||expired(v['technicalInspectionExpiry'])||expired(v['vignetteExpiry'])).length;
    final shown=vehicles.where((v){
      final match=['registrationNumber','modelName','insuranceProvider','vin'].any((k)=>val(v,k).toLowerCase().contains(q));
      final alert=expired(v['insuranceExpiry'])||expired(v['technicalInspectionExpiry'])||expired(v['vignetteExpiry']);
      return match&&(filter=='all'||(filter=='alerts'&&alert)||(filter=='service'&&val(v,'nextServiceDate').isNotEmpty));
    }).toList();
    return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      const Text('Registre du parc automobile',style:TextStyle(fontSize:25,fontWeight:FontWeight.w900,color:AppColors.ink)),
      const SizedBox(height:6),const Text('Le dossier complet de chaque voiture : identité, kilométrage, assurance, contrôle technique, échéances et interventions.',style:TextStyle(color:AppColors.muted,fontSize:12)),
      const SizedBox(height:14),
      Wrap(spacing:10,runSpacing:10,children:[
        _metric('VÉHICULES',vehicles.length.toString()),
        _metric('ALERTES',alertCount.toString(),alertCount>0),
        _metric('KILOMÉTRAGE PARC',vehicles.fold<int>(0,(s,v)=>s+((v['currentMileage'] as num?)?.toInt()??0)).toString()),
      ]),
      const SizedBox(height:14),TextField(onChanged:(s)=>setState(()=>query=s),decoration:const InputDecoration(prefixIcon:Icon(Icons.search),hintText:'Rechercher immatriculation, modèle, assureur, VIN…')),
      const SizedBox(height:8),Wrap(spacing:8,children:[
        ChoiceChip(label:const Text('Tous'),selected:filter=='all',onSelected:(_)=>setState(()=>filter='all')),
        ChoiceChip(label:Text('Alertes ($alertCount)'),selected:filter=='alerts',onSelected:(_)=>setState(()=>filter='alerts')),
        ChoiceChip(label:const Text('Révisions'),selected:filter=='service',onSelected:(_)=>setState(()=>filter='service')),
      ]),
      const SizedBox(height:10),Container(width:double.infinity,decoration:BoxDecoration(color:Colors.white,border:Border.all(color:AppColors.border),borderRadius:BorderRadius.circular(12)),
        child:SingleChildScrollView(scrollDirection:Axis.horizontal,child:DataTable(
          columns:const[DataColumn(label:Text('IMMATRICULATION')),DataColumn(label:Text('MODÈLE')),DataColumn(label:Text('VIN')),DataColumn(label:Text('ANNÉE')),DataColumn(label:Text('COULEUR')),DataColumn(label:Text('ÉTAT')),DataColumn(label:Text('KM')),DataColumn(label:Text('ASSUREUR')),DataColumn(label:Text('ASSURANCE')),DataColumn(label:Text('VISITE TECHNIQUE')),DataColumn(label:Text('VIGNETTE')),DataColumn(label:Text('DERNIÈRE RÉVISION')),DataColumn(label:Text('PROCHAINE RÉVISION')),DataColumn(label:Text('ACTIONS'))],
          rows:[for(final v in shown)DataRow(cells:[
            DataCell(Text(val(v,'registrationNumber'),style:const TextStyle(fontWeight:FontWeight.bold))),
            DataCell(Text(val(v,'modelName'))),DataCell(Text(val(v,'vin'))),DataCell(Text(val(v,'year'))),DataCell(Text(val(v,'color'))),DataCell(Text(val(v,'status'))),
            DataCell(Text(val(v,'currentMileage').isEmpty?'—':val(v,'currentMileage')+' km')),
            DataCell(Text(val(v,'insuranceProvider'))),DataCell(_expiry(v['insuranceExpiry'])),DataCell(_expiry(v['technicalInspectionExpiry'])),DataCell(_expiry(v['vignetteExpiry'])),
            DataCell(Text(val(v,'lastServiceDate'))),DataCell(Text(val(v,'nextServiceDate').isEmpty?'—':val(v,'nextServiceDate')+' / '+val(v,'nextServiceMileage')+' km')),
            DataCell(Row(mainAxisSize:MainAxisSize.min,children:[IconButton(tooltip:'Fiche complète',onPressed:()=>edit(v),icon:const Icon(Icons.edit_outlined)),IconButton(tooltip:'Ajouter intervention',onPressed:()=>service(v),icon:const Icon(Icons.build_outlined))])),
          ])],
        )),
      ),
      const SizedBox(height:8),Text('Lignes affichées : '+shown.length.toString(),style:const TextStyle(color:AppColors.muted,fontSize:10)),
    ]);
  }
  Widget _expiry(Object? raw){final s=(raw??'').toString();if(s.isEmpty)return const Text('À renseigner',style:TextStyle(color:AppColors.muted,fontSize:11));final bad=expired(s);return Text(s,style:TextStyle(fontSize:11,fontWeight:bad?FontWeight.w900:FontWeight.normal,color:bad?const Color(0xFFB3261E):AppColors.ink));}
  Widget _metric(String title,String value,[bool warning=false])=>Container(padding:const EdgeInsets.all(13),decoration:BoxDecoration(color:Colors.white,border:Border.all(color:AppColors.border),borderRadius:BorderRadius.circular(12)),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(title,style:const TextStyle(fontSize:9,color:AppColors.muted,fontWeight:FontWeight.w900)),const SizedBox(height:5),Text(value,style:TextStyle(fontSize:20,fontWeight:FontWeight.w900,color:warning?const Color(0xFFB3261E):AppColors.ink))]));
}
