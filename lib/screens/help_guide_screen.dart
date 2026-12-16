import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../config/app_links.dart';

class _HelpTopic {
  final IconData icon;
  final String title;
  final String summary;
  final List<String> steps;

  const _HelpTopic({
    required this.icon,
    required this.title,
    required this.summary,
    required this.steps,
  });
}

/// Offline in-app documentation mirroring the GitHub Pages Help Center so users
/// can look up how to publish tournaments, share PINs, or use LAN without signal.
class HelpGuideScreen extends StatefulWidget {
  const HelpGuideScreen({super.key});

  @override
  State<HelpGuideScreen> createState() => _HelpGuideScreenState();
}

class _HelpGuideScreenState extends State<HelpGuideScreen> {
  String _query = '';

  static const List<_HelpTopic> _topics = [
    _HelpTopic(
      icon: Icons.emoji_events_outlined,
      title: 'Crear torneos y elegir formato',
      summary: 'Liga, Eliminación, Doble Eliminación, Grupos + Playoffs y Suizo.',
      steps: [
        'Pulsa "Crear Torneo" y elige el deporte, modalidad (Equipos o Jugadores) y formato.',
        'En Eliminación / Grupos puedes activar 3er puesto o llaves de ida y vuelta.',
        'En Sistema Suizo la app evita revanchas y calcula desempate Buchholz.',
        'Antes de cargar resultados puedes agregar, quitar o re-sortear participantes en la pestaña Equipos.',
      ],
    ),
    _HelpTopic(
      icon: Icons.cloud_upload_outlined,
      title: 'Publicar Online en Vivo y compartir PIN',
      summary: 'Sincronización automática por defecto y acceso de edición por PIN.',
      steps: [
        'Por defecto cada torneo nuevo se publica en la nube con código TF-XXX-YYY (guardando también una copia offline local). Puedes activarlo/desactivarlo al crear el torneo o en la pestaña Compartir.',
        'Opcionalmente define un PIN (4 a 8 dígitos) al crear o en Compartir → "PIN". Quienes no tengan PIN solo podrán ver en tiempo real.',
        'Para seguirlo en otro teléfono: escanea el QR de Compartir, toca el enlace de invitación o ingresa el código TF-XXX-YYY en Inicio.',
        'Para que otro árbitro edite resultados: abre el torneo con el código y toca "PIN" o "Desbloquear con PIN" en Compartir.',
      ],
    ),
    _HelpTopic(
      icon: Icons.sports_score_outlined,
      title: 'Marcadores, sets, goleadores y W.O.',
      summary: 'Registrar resultados y corregir errores sin romper las llaves.',
      steps: [
        'Toca cualquier partido en la pestaña Partidos para ingresar marcador o sets.',
        'Puedes registrar anotadores/goleadores para armar la tabla de goleadores automáticamente.',
        'Si activas Walkover (W.O.), se aplica el marcador por defecto configurado en Ajustes.',
        'Si te equivocas en una eliminatoria, usa "Limpiar resultado": la app limpia y recalcula las llaves siguientes.',
      ],
    ),
    _HelpTopic(
      icon: Icons.event_repeat_outlined,
      title: 'Programar jornadas y alarmas previas',
      summary: 'Asignar horarios masivos a una fecha y activar recordatorios.',
      steps: [
        'En Partidos pulsa el chip "Programar jornada".',
        'Selecciona la ronda, hora inicial, intervalo en minutos y número de canchas.',
        'En Ajustes → Notificaciones activa recordatorios (15, 30 o 60 min antes).',
      ],
    ),
    _HelpTopic(
      icon: Icons.wifi_tethering,
      title: 'Compartir sin internet (.torneo, LAN, PNG y PDF)',
      summary: 'Opciones cuando no hay cobertura en la cancha.',
      steps: [
        'Archivo .torneo: envíalo por WhatsApp o Telegram desde Compartir → "Enviar .torneo".',
        'Servidor LAN: con el mismo Wi-Fi o Hotspot, inicia el servidor y deja que escaneen el QR.',
        'Exporta la tabla o llaves como imagen PNG o descarga el reporte completo en PDF.',
      ],
    ),
    _HelpTopic(
      icon: Icons.backup_outlined,
      title: 'Respaldos, idioma y solo lectura',
      summary: 'Copias de seguridad .json, cambio de idioma y dudas frecuentes.',
      steps: [
        'Si un torneo dice "Solo lectura", fue abierto como seguidor: usa "PIN" si tienes permiso de árbitro o "Duplicar como torneo propio".',
        'En Ajustes → Apariencia puedes cambiar entre Idioma del dispositivo, Español, English y Português.',
        'Usa "Exportar respaldo" en Ajustes para guardar todos tus torneos en un archivo .json.',
      ],
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final filtered = _topics.where((t) {
      if (q.isEmpty) return true;
      return t.title.toLowerCase().contains(q) ||
          t.summary.toLowerCase().contains(q) ||
          t.steps.any((s) => s.toLowerCase().contains(q));
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Ayuda y Guía de Uso'),
        actions: [
          IconButton(
            tooltip: 'Abrir guía completa en la web',
            onPressed: _openWebGuide,
            icon: const Icon(Icons.open_in_browser),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            decoration: const InputDecoration(
              hintText: 'Buscar tema: PIN, Suizo, LAN, .torneo...',
              prefixIcon: Icon(Icons.search),
            ),
            onChanged: (v) => setState(() => _query = v),
          ),
          const SizedBox(height: 14),
          if (filtered.isEmpty)
            const Padding(
              padding: EdgeInsets.all(28),
              child: Text(
                'No encontramos guías para esa búsqueda. Prueba con "PIN", "Suizo" o "LAN".',
                textAlign: TextAlign.center,
              ),
            )
          else
            for (final topic in filtered)
              Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ExpansionTile(
                  leading: Icon(
                    topic.icon,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  title: Text(
                    topic.title,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    topic.summary,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                  children: [
                    for (var i = 0; i < topic.steps.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${i + 1}. ',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                            ),
                            Expanded(child: Text(topic.steps[i])),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
        ],
      ),
    );
  }

  Future<void> _openWebGuide() async {
    final uri = Uri.parse(AppLinks.helpCenterUrl);
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No se pudo abrir el navegador en este dispositivo.'),
        ),
      );
    }
  }
}
