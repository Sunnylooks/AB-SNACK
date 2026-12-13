import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

class LocationPage extends StatefulWidget {
  final LatLng? point;
  const LocationPage(this.point, {super.key});
  @override
  State<LocationPage> createState() => _LocationPageState();
}

class _LocationPageState extends State<LocationPage> {
  late LatLng? point = widget.point;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Ketuk lokasi tujuan')),
    body: SafeArea(
      child: Column(
        children: [
          Expanded(
            child: FlutterMap(
              options: MapOptions(
                initialCenter: point ?? const LatLng(-6.19, 106.61),
                initialZoom: point == null ? 13 : 17,
                onTap: (_, p) => setState(() => point = p),
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.example.ab_snack',
                  maxNativeZoom: 19,
                ),
                if (point != null)
                  MarkerLayer(
                    markers: [
                      Marker(
                        point: point!,
                        alignment: Alignment.topCenter,
                        width: 42,
                        height: 42,
                        child: const Icon(
                          Icons.location_on,
                          size: 42,
                          color: Color(0xffa51f27),
                        ),
                      ),
                    ],
                  ),
                Align(
                  alignment: Alignment.bottomRight,
                  child: ColoredBox(
                    color: Colors.white,
                    child: TextButton(
                      onPressed: () => launchUrl(
                        Uri.parse('https://www.openstreetmap.org/copyright'),
                      ),
                      child: const Text('© OpenStreetMap contributors'),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: FilledButton(
              onPressed: point == null
                  ? null
                  : () => Navigator.pop(context, point),
              child: const Text('Gunakan titik ini'),
            ),
          ),
        ],
      ),
    ),
  );
}
