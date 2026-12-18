import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import '../../../../app/theme/app_theme.dart';
import 'admin_error_box.dart';
import 'invoice_pdf.dart';

class InvoicesSection extends StatefulWidget {
  const InvoicesSection({super.key});
  @override State<InvoicesSection> createState()=>_InvoicesSectionState();
}
class _InvoicesSectionState extends State<InvoicesSection>{
  final fn=FirebaseFunctions.instanceFor(region:'europe-west1');
  final search=TextEditingController();
  bool loading=true;Object? error;List<Map<String,dynamic>> invoices=[];
  @override void initState(){super.initState();load();}
  @override void dispose(){search.dispose();super.dispose();}
  List<Map<String,dynamic>> list(dynamic raw)=>[for(final e in (raw as List? ?? const []))Map<String,dynamic>.from(e as Map)];
  Future<void> load()async{setState(()=>loading=true);try{final r=await fn.httpsCallable('listAdminInvoices').call();if(!mounted)return;setState(() { invoices=list((r.data as Map)['invoices']); loading=false; error=null; });}catch(e){if(!mounted)return;setState(() { error=e; loading=false; });}}
  void message(String s){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(s)));}
  Future<void> create()async{
    final client=TextEditingController(),ice=TextEditingController(),desc=TextEditingController(text:'Location de voiture'),qty=TextEditingController(text:'1'),price=TextEditingController(text:'200'),vat=TextEditingController(text:'20'),notes=TextEditingController();
    var method='VIREMENT';final key=GlobalKey<FormState>();
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,sd)=>AlertDialog(
      title:const Text('Nouvelle facture'),
      content:SizedBox(width:520,child:Form(key:key,child:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        TextFormField(controller:client,decoration:const InputDecoration(labelText:'Client / Société *'),validator:(v)=>(v??'').trim().isEmpty?'Nom requis':null),
        TextFormField(controller:ice,decoration:const InputDecoration(labelText:'ICE client')),
        TextFormField(controller:desc,decoration:const InputDecoration(labelText:'Voiture / Désignation *'),validator:(v)=>(v??'').trim().isEmpty?'Désignation requise':null),
        Row(children:[
          Expanded(child:TextFormField(controller:qty,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Nombre de jours'),validator:(v)=>(int.tryParse(v??'')??0)<=0?'Quantité invalide':null)),
          const SizedBox(width:10),
          Expanded(child:TextFormField(controller:price,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Prix par jour (MAD)'),validator:(v)=>(double.tryParse(v??'')??-1)<0?'Prix invalide':null)),
        ]),
        Row(children:[
          Expanded(child:TextFormField(controller:vat,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'TVA (%)'),validator:(v){final n=double.tryParse(v??'');return n==null||n<0||n>100?'TVA invalide':null;})),
          const SizedBox(width:10),
          Expanded(child:DropdownButtonFormField<String>(value:method,decoration:const InputDecoration(labelText:'Règlement'),items:const[
            DropdownMenuItem(value:'VIREMENT',child:Text('Virement')),DropdownMenuItem(value:'ESPÈCES',child:Text('Espèces')),DropdownMenuItem(value:'CARTE',child:Text('Carte')),DropdownMenuItem(value:'CHÈQUE',child:Text('Chèque')),DropdownMenuItem(value:'AUTRE',child:Text('Autre')),
          ],onChanged:(v){if(v!=null)sd(()=>method=v);})),
        ]),
        TextFormField(controller:notes,maxLines:2,decoration:const InputDecoration(labelText:'Notes / détails supplémentaires')),
      ])))),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Annuler')),FilledButton(onPressed:(){if(key.currentState!.validate())Navigator.pop(ctx,true);},child:const Text('Créer et générer PDF'))],
    )));
    if(ok==true){try{
      final q=int.parse(qty.text),p=double.parse(price.text);
      final r=await fn.httpsCallable('createAdminInvoice').call({
        'clientName':client.text.trim(),'clientIce':ice.text.trim(),'invoiceDate':DateTime.now().toIso8601String().substring(0,10),
        'paymentMethod':method,'vatRate':double.parse(vat.text),
        'items':[{'description':desc.text.trim(),'quantity':q,'unitPriceMad':p,'totalMad':q*p}],
        'notes':notes.text.trim(),
      });
      final invoice=Map<String,dynamic>.from(r.data as Map);
      await printInvoicePdf(invoice);await load();message('Facture créée : '+(invoice['invoiceNumber']??'').toString());
    }catch(e){message('Impossible de créer la facture : '+e.toString());}}
    for(final c in [client,ice,desc,qty,price,vat,notes]){c.dispose();}
  }
  @override Widget build(BuildContext context){
    final q=search.text.trim().toLowerCase();
    final rows=invoices.where((i)=>[i['invoiceNumber'],i['clientName'],i['clientIce']].any((v)=>(v??'').toString().toLowerCase().contains(q))).toList();
    final sum=invoices.fold<double>(0,(s,i)=>s+((i['totalMad'] as num?)?.toDouble()??0));
    return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      const Text('Factures',style:TextStyle(color:AppColors.ink,fontSize:25,fontWeight:FontWeight.w900)),
      const SizedBox(height:6),const Text('Archive complète des factures : recherchez, réimprimez ou créez une facture personnalisée.',style:TextStyle(color:AppColors.muted,fontSize:12)),
      const SizedBox(height:14),Wrap(spacing:10,children:[
        FilledButton.icon(onPressed:create,icon:const Icon(Icons.add),label:const Text('Nouvelle facture')),
        OutlinedButton.icon(onPressed:load,icon:const Icon(Icons.refresh),label:const Text('Actualiser')),
      ]),
      const SizedBox(height:12),TextField(controller:search,onChanged:(_)=>setState((){}),decoration:const InputDecoration(prefixIcon:Icon(Icons.search),hintText:'Rechercher numéro, client ou ICE')),
      const SizedBox(height:12),
      if(!loading&&error==null)Container(width:double.infinity,padding:const EdgeInsets.all(15),decoration:BoxDecoration(color:Colors.white,border:Border.all(color:AppColors.border),borderRadius:BorderRadius.circular(12)),child:Wrap(spacing:30,children:[
        _stat('FACTURES',invoices.length.toString()),_stat('TOTAL TTC',sum.toStringAsFixed(2)+' MAD'),
      ])),
      if(loading)const Center(child:Padding(padding:EdgeInsets.all(40),child:CircularProgressIndicator())),
      if(error!=null)AdminErrorBox(error:error,onRetry:load,title:'Factures indisponibles'),
      if(!loading&&error==null&&rows.isEmpty)const Padding(padding:EdgeInsets.all(22),child:Text('Aucune facture enregistrée pour le moment.',style:TextStyle(color:AppColors.muted))),
      for(final i in rows)Card(color:Colors.white,elevation:0,margin:const EdgeInsets.only(bottom:8),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(12),side:const BorderSide(color:AppColors.border)),
        child:ListTile(
          leading:const CircleAvatar(backgroundColor:AppColors.paleGreen,child:Icon(Icons.receipt_long_outlined,color:AppColors.green)),
          title:Text((i['invoiceNumber']??'Facture').toString(),style:const TextStyle(fontWeight:FontWeight.w900,color:AppColors.ink)),
          subtitle:Text((i['clientName']??'Client').toString()+' · '+(i['invoiceDate']??'').toString()+' · '+(i['paymentMethod']??'').toString(),style:const TextStyle(fontSize:11,color:AppColors.muted)),
          trailing:Wrap(mainAxisSize:MainAxisSize.min,crossAxisAlignment:WrapCrossAlignment.center,children:[
            Text(((i['totalMad'] as num?)??0).toStringAsFixed(2)+' MAD',style:const TextStyle(fontWeight:FontWeight.w900,color:AppColors.green)),
            IconButton(tooltip:'Imprimer / PDF',onPressed:()=>printInvoicePdf(i),icon:const Icon(Icons.picture_as_pdf_outlined)),
          ]),
        ),
      ),
    ]);
  }
  Widget _stat(String a,String b)=>Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(a,style:const TextStyle(fontSize:9,color:AppColors.muted,fontWeight:FontWeight.w900)),const SizedBox(height:4),Text(b,style:const TextStyle(fontSize:18,color:AppColors.ink,fontWeight:FontWeight.w900))]);
}
