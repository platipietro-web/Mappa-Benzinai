import 'package:flutter/material.dart';
import 'package:mappa_prezzi_benzina/presentation/theme/app_theme.dart';

/// Larghezza massima del testo: righe comode da leggere anche su desktop.
const double _kMaxTextWidth = 720;

class LegalPage extends StatelessWidget {
  const LegalPage({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundColor,
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Indietro',
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text('Informativa sulla Privacy'),
      ),
      body: SelectionArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
              AppSpace.md, AppSpace.xs, AppSpace.md, AppSpace.xxl),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: _kMaxTextWidth),
              child: Container(
                padding: const EdgeInsets.fromLTRB(
                    AppSpace.lg, AppSpace.xl, AppSpace.lg, AppSpace.lg),
                decoration: BoxDecoration(
                  color: AppTheme.surfaceColor,
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                  boxShadow: AppShadows.card,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _section(
                      'Informativa sulla Privacy',
                      'Ultimo aggiornamento: maggio 2026\n\n'
                      'La presente informativa descrive come Mappa Benzinai ("l\'app", "noi") '
                      'raccoglie, utilizza e protegge i tuoi dati personali in conformità al '
                      'Regolamento Generale sulla Protezione dei Dati (GDPR – Reg. UE 2016/679) '
                      'e al D.Lgs. 196/2003 (Codice Privacy italiano).',
                    ),
                    _section(
                      '1. Titolare del Trattamento',
                      'Il titolare del trattamento dei dati è Pietro Plati, raggiungibile '
                      'all\'indirizzo: plati.pietro@gmail.com\n\n'
                      'Per qualsiasi questione relativa alla privacy puoi scrivere a questo indirizzo.',
                    ),
                    _section(
                      '2. Dati Raccolti',
                      'Raccogliamo esclusivamente i dati necessari al funzionamento dell\'app:\n\n'
                      '• Indirizzo e-mail e nome (solo se ti registri)\n'
                      '• Password (conservata in forma cifrata da Firebase Auth)\n'
                      '• Posizione geografica (GPS, solo mentre usi l\'app e solo con il tuo consenso)\n'
                      '• Stazioni preferite salvate\n'
                      '• Profili veicolo (tipo carburante, consumo, capienza serbatoio)\n'
                      '• Storico rifornimenti inseriti manualmente\n\n'
                      'Gli utenti anonimi (senza registrazione) non forniscono dati personali '
                      'identificabili. Viene assegnato un ID anonimo temporaneo da Firebase.',
                    ),
                    _section(
                      '3. Finalità e Base Giuridica del Trattamento',
                      '• Erogazione del servizio (art. 6 par. 1 lett. b GDPR): mostrarti le stazioni '
                      'vicine, salvare preferiti e profilo veicolo.\n\n'
                      '• Consenso (art. 6 par. 1 lett. a GDPR): accesso alla posizione GPS. '
                      'Puoi revocare il consenso in qualsiasi momento dalle impostazioni del dispositivo.\n\n'
                      '• Legittimo interesse (art. 6 par. 1 lett. f GDPR): prevenzione di abusi '
                      'e miglioramento del servizio tramite log tecnici anonimi.',
                    ),
                    _section(
                      '4. Conservazione dei Dati',
                      'I tuoi dati sono conservati finché mantieni un account attivo. '
                      'Puoi eliminare il tuo account in qualsiasi momento dalla sezione Profilo '
                      'dell\'app: tutti i tuoi dati saranno cancellati definitivamente entro 30 giorni.\n\n'
                      'I dati di posizione non vengono mai memorizzati sui nostri server: '
                      'vengono usati solo in tempo reale sul tuo dispositivo.',
                    ),
                    _section(
                      '5. Condivisione dei Dati con Terze Parti',
                      'Non vendiamo né cediamo i tuoi dati a terzi a fini commerciali.\n\n'
                      'I dati sono trattati dai seguenti sub-responsabili:\n\n'
                      '• Google Firebase (Firebase Auth, Cloud Firestore) – Google LLC, USA. '
                      'Il trasferimento è disciplinato dalle Standard Contractual Clauses della CE.\n\n'
                      '• OpenStreetMap Foundation – per le mappe. I tile OSM sono caricati '
                      'senza trasferimento di dati personali.\n\n'
                      '• Ministero dell\'Ambiente e della Sicurezza Energetica (MIMIT) – dati '
                      'pubblici sui prezzi carburanti, nessun dato personale condiviso.',
                    ),
                    _section(
                      '6. I Tuoi Diritti (GDPR)',
                      'Hai il diritto di:\n\n'
                      '• Accedere ai tuoi dati (art. 15)\n'
                      '• Rettificare dati inesatti (art. 16)\n'
                      '• Cancellare i tuoi dati ("diritto all\'oblio", art. 17)\n'
                      '• Limitare il trattamento (art. 18)\n'
                      '• Portabilità dei dati (art. 20)\n'
                      '• Opporti al trattamento (art. 21)\n\n'
                      'Per esercitare questi diritti, scrivici a plati.pietro@gmail.com. '
                      'Risponderemo entro 30 giorni. Hai inoltre il diritto di proporre reclamo '
                      'al Garante per la Protezione dei Dati Personali (www.garanteprivacy.it).',
                    ),
                    _section(
                      '7. Sicurezza',
                      'Utilizziamo Firebase Authentication per la gestione delle credenziali, '
                      'che cifra le password. Le comunicazioni avvengono sempre tramite HTTPS. '
                      'Le regole Firestore garantiscono che ogni utente acceda solo ai propri dati.',
                    ),
                    _section(
                      '8. Minori',
                      'L\'app non è destinata a minori di 13 anni. Non raccogliamo '
                      'consapevolmente dati di minori. Se vieni a conoscenza di dati di un minore '
                      'inseriti nell\'app, contattaci per la loro immediata cancellazione.',
                    ),
                    _section(
                      '9. Modifiche alla Privacy Policy',
                      'Potremmo aggiornare questa informativa. In caso di modifiche sostanziali '
                      'ti avviseremo tramite una notifica nell\'app. La data in cima al documento '
                      'indica l\'ultima revisione.',
                    ),
                    _section(
                      '10. Attribuzione Dati Geografici',
                      'I dati cartografici sono forniti da © OpenStreetMap contributors, '
                      'disponibili sotto licenza ODbL (Open Database Licence). '
                      'I prezzi carburanti provengono dal dataset pubblico del Ministero '
                      'dell\'Ambiente e della Sicurezza Energetica (MIMIT).',
                    ),
                    // Contatti in evidenza
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                          horizontal: AppSpace.md, vertical: AppSpace.sm),
                      decoration: BoxDecoration(
                        color: AppTheme.primarySoft,
                        borderRadius: BorderRadius.circular(AppRadius.md),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.mail_outline_rounded,
                              size: 20, color: AppTheme.primaryColor),
                          const SizedBox(width: AppSpace.sm),
                          Expanded(
                            child: Text(
                              'Contatti: plati.pietro@gmail.com',
                              style: AppText.bodyStrong.copyWith(
                                color: AppTheme.primaryDark,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _section(String title, String body) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(title, style: AppText.title),
          ),
          const SizedBox(height: AppSpace.xs),
          Text(
            body,
            style: AppText.body.copyWith(
              height: 1.65,
              color: AppTheme.textSecondaryColor,
            ),
          ),
        ],
      ),
    );
  }
}
