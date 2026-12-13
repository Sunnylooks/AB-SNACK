// Kolom alamat dan peta kecil di formulir pengiriman kasir.
// search() mencari saran lewat Photon setelah pengguna berhenti mengetik.
// select() dan onPositionChanged mengirim alamat serta titik tujuan ke kasir.
// Alamat tetap bisa dipakai tanpa pin jika pencarian gagal.

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

class DeliveryAddress extends StatefulWidget {
  const DeliveryAddress(this.address, this.point, this.onChanged, {super.key});
  final String address;
  final LatLng? point;
  final void Function(String, LatLng?) onChanged;

  @override
  State<DeliveryAddress> createState() => _DeliveryAddressState();
}

class _DeliveryAddressState extends State<DeliveryAddress> {
  late final text = TextEditingController(text: widget.address);
  late LatLng? point = widget.point;
  Timer? timer;
  Map<String, LatLng> matches = {};
  String? hint;
  bool loading = false;

  @override
  void dispose() {
    timer?.cancel();
    text.dispose();
    super.dispose();
  }

  void search(String value) {
    timer?.cancel();
    final query = value.trim();
    widget.onChanged(query, null);
    setState(() {
      matches = {};
      point = null;
      hint = null;
      loading = query.length >= 4;
    });
    if (!loading) return;
    timer = Timer(const Duration(milliseconds: 650), () async {
      final request = timer;
      final results = <String, LatLng>{};
      String? error;
      try {
        const host = String.fromEnvironment(
          'PHOTON_HOST',
          defaultValue: 'photon.komoot.io',
        );
        final response = await http
            .get(
              Uri.https(host, '/api/', {
                'q': query,
                'countrycode': 'ID',
                'limit': '5',
                'lat': '-6.19',
                'lon': '106.61',
              }),
              headers: kIsWeb
                  ? null
                  : const {
                      'User-Agent': 'AB-SNACK/1.1 (https://github.com/Sunnylooks/AB-SNACK)',
                    },
            )
            .timeout(const Duration(seconds: 6));
        if (response.statusCode != 200) throw const FormatException();
        for (final f in jsonDecode(
          utf8.decode(response.bodyBytes),
        )['features']) {
          final p = f['properties'];
          final xy = f['geometry']['coordinates'];
          final label = {
            p['name'],
            p['street'],
            p['housenumber'],
            p['district'],
            p['city'],
            p['state'],
          }.whereType<String>().where((s) => s.isNotEmpty).join(', ');
          if (label.isNotEmpty && label.length <= 300) {
            results.putIfAbsent(
              label,
              () => LatLng(xy[1].toDouble(), xy[0].toDouble()),
            );
          }
          if (results.length == 3) break;
        }
      } catch (_) {
        error =
            'Pencarian tidak tersedia. Alamat tetap bisa dipakai tanpa pin.';
      }
      if (!mounted || request != timer) return;
      setState(() {
        loading = false;
        matches = results;
        if (results.isEmpty) hint = error ?? 'Lokasi tidak ditemukan. Coba tambahkan nama kota atau pakai alamat tanpa pin.';
      });
    });
  }

  void select(LatLng? location) {
    FocusScope.of(context).unfocus();
    setState(() {
      point = location;
      matches = {};
      hint = null;
    });
    widget.onChanged(text.text.trim(), location);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextFormField(
        controller: text,
        scrollPadding: const EdgeInsets.only(bottom: 150),
        maxLines: 3,
        minLines: 1,
        maxLength: 300,
        textInputAction: TextInputAction.done,
        decoration: const InputDecoration(
          labelText: 'Alamat pengiriman',
          hintText: 'Nama jalan atau tempat, kota',
          counterText: '',
        ),
        onChanged: search,
        validator: (s) => s!.trim().isEmpty ? 'Isi alamat pengiriman.' : null,
      ),
      if (loading) const LinearProgressIndicator(),
      if (hint != null)
        Text(hint!, style: Theme.of(context).textTheme.bodySmall),
      for (final entry in matches.entries)
        ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: Text(entry.key),
          onTap: () {
            text.text = entry.key;
            select(entry.value);
          },
        ),
      if (point != null) ...[
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            height: 164,
            child: FlutterMap(
              options: MapOptions(
                initialCenter: point!,
                initialZoom: 17,
                interactionOptions: const InteractionOptions(
                  flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                ),
                onPositionChanged: (camera, gesture) {
                  if (gesture) {
                    point = camera.center;
                    widget.onChanged(text.text.trim(), point);
                  }
                },
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.example.ab_snack',
                  maxNativeZoom: 19,
                ),
                const Center(
                  child: IgnorePointer(
                    child: Padding(
                      padding: EdgeInsets.only(bottom: 36),
                      child: Icon(
                        Icons.location_on,
                        size: 40,
                        color: Color(0xffa51f27),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Row(
          children: [
            const Expanded(child: Text('Geser peta untuk menyesuaikan pin.')),
            TextButton(
              onPressed: () => select(null),
              child: const Text('Hapus pin'),
            ),
          ],
        ),
      ],
      if (matches.isNotEmpty || point != null)
        Align(
          alignment: Alignment.centerRight,
          child: InkWell(
            onTap: () =>
                launchUrl(Uri.parse('https://www.openstreetmap.org/copyright')),
            child: const Text(
              'Photon · © OpenStreetMap contributors',
              style: TextStyle(fontSize: 11),
            ),
          ),
        ),
    ],
  );
}
