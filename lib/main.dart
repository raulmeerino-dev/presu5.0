import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'database/database_helper.dart';
import 'models/patient.dart';
import 'screens/create_estimate_screen.dart';
import 'screens/history_screen.dart';
import 'screens/home_screen.dart';
import 'screens/session_flow_screen.dart';
import 'screens/settings_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  if (!kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.linux ||
          defaultTargetPlatform == TargetPlatform.macOS)) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }

  runApp(const OdontoPresupuestoApp());
}

class OdontoPresupuestoApp extends StatelessWidget {
  const OdontoPresupuestoApp({super.key});

  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF0B7A75),
      brightness: Brightness.light,
    );

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'PresDent',
      builder: (context, child) {
        return Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (_) => FocusManager.instance.primaryFocus?.unfocus(),
          child: child,
        );
      },
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: colorScheme,
        scaffoldBackgroundColor: const Color(0xFFF5F7F8),
        appBarTheme: const AppBarTheme(centerTitle: false),
        cardTheme: CardThemeData(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          margin: EdgeInsets.zero,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: colorScheme.outlineVariant),
          ),
        ),
      ),
      home: SessionFlowScreen(
        onSessionReady: (selection) {
          return MainShell(
            doctorId: selection.doctor.id,
            doctorName: selection.doctor.name,
            selectedPatientId: selection.patientId,
            selectedPatientName: selection.patientName,
          );
        },
      ),
    );
  }
}

class MainShell extends StatefulWidget {
  final int? doctorId;
  final String doctorName;
  final int? selectedPatientId;
  final String? selectedPatientName;

  const MainShell({
    super.key,
    required this.doctorId,
    required this.doctorName,
    required this.selectedPatientId,
    this.selectedPatientName,
  });

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  final _db = DatabaseHelper.instance;
  int _currentIndex = 0;
  late int? _activeDoctorId;
  late String _activeDoctorName;
  late int? _activePatientId;
  late String? _activePatientName;
  static const _clinicLogoAssetCandidates = [
    'assets/images/LOGOSINFONDO.png',
    'assets/images/LOGO PERFIL WHATSAPP 3.png',
    'assets/images/app_icon.png',
  ];

  @override
  void initState() {
    super.initState();
    _activeDoctorId = widget.doctorId;
    _activeDoctorName = widget.doctorName;
    _activePatientId = widget.selectedPatientId;
    _activePatientName = widget.selectedPatientName;
  }

  Widget _buildClinicLogo() {
    return Container(
      width: 34,
      height: 34,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Image.asset(
        _clinicLogoAssetCandidates.first,
        fit: BoxFit.contain,
        errorBuilder: (_, error, stackTrace) => Image.asset(
          _clinicLogoAssetCandidates.last,
          fit: BoxFit.contain,
          errorBuilder: (_, fallbackError, fallbackStackTrace) => const Icon(Icons.local_hospital, size: 18),
        ),
      ),
    );
  }

  void _openNewEstimate() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CreateEstimateScreen(
          initialPatientId: _activePatientId,
        ),
      ),
    );
    setState(() {});
  }

  Future<void> _openSessionSwitcher() async {
    final doctors = await _db.getDoctors();
    if (!mounted) return;
    if (doctors.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No hay doctores disponibles para cambiar sesión.')),
      );
      return;
    }

    int? selectedDoctorId = _activeDoctorId ?? doctors.first.id;
    List<Patient> patients = await _db.getPatients(doctorId: selectedDoctorId);
    if (!mounted) return;
    int? selectedPatientId = patients.any((p) => p.id == _activePatientId) ? _activePatientId : null;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Cambiar sesión',
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<int>(
                      initialValue: selectedDoctorId,
                      items: doctors
                          .map((d) => DropdownMenuItem<int>(value: d.id, child: Text(d.name)))
                          .toList(),
                      onChanged: (value) async {
                        if (value == null) return;
                        selectedDoctorId = value;
                        selectedPatientId = null;
                        setSheetState(() {});
                        final loaded = await _db.getPatients(doctorId: selectedDoctorId);
                        if (!mounted) return;
                        setSheetState(() {
                          patients = loaded;
                        });
                      },
                      decoration: const InputDecoration(
                        labelText: 'Doctor',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<int?>(
                      initialValue: selectedPatientId,
                      items: [
                        const DropdownMenuItem<int?>(
                          value: null,
                          child: Text('Sin paciente'),
                        ),
                        ...patients.map(
                          (p) => DropdownMenuItem<int?>(
                            value: p.id,
                            child: Text(p.name),
                          ),
                        ),
                      ],
                      onChanged: (value) => setSheetState(() => selectedPatientId = value),
                      decoration: const InputDecoration(
                        labelText: 'Paciente',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    FilledButton.icon(
                      onPressed: () {
                        final selectedDoctor = doctors.where((d) => d.id == selectedDoctorId).firstOrNull;
                        if (selectedDoctor == null) return;
                        final selectedPatient = patients.where((p) => p.id == selectedPatientId).firstOrNull;

                        setState(() {
                          _activeDoctorId = selectedDoctor.id;
                          _activeDoctorName = selectedDoctor.name;
                          _activePatientId = selectedPatient?.id;
                          _activePatientName = selectedPatient?.name;
                        });

                        Navigator.pop(sheetContext);
                      },
                      icon: const Icon(Icons.check),
                      label: const Text('Aplicar sesión'),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _goBackToSessionFlow() async {
    await Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => SessionFlowScreen(
          onSessionReady: (selection) {
            return MainShell(
              doctorId: selection.doctor.id,
              doctorName: selection.doctor.name,
              selectedPatientId: selection.patientId,
              selectedPatientName: selection.patientName,
            );
          },
        ),
      ),
    );
  }

  Future<bool> _handleBackPressed() async {
    if (_currentIndex != 0) {
      setState(() => _currentIndex = 0);
      return false;
    }

    await _goBackToSessionFlow();
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final screens = [
      HomeScreen(onRefreshParent: () => setState(() {})),
      HistoryScreen(onRefreshParent: () => setState(() {})),
      const SettingsScreen(),
    ];

    return PopScope<void>(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _handleBackPressed();
      },
      child: Scaffold(
        body: screens[_currentIndex],
        floatingActionButton: _currentIndex == 2
            ? null
            : FloatingActionButton.extended(
                onPressed: _openNewEstimate,
                icon: const Icon(Icons.add),
                label: const Text('Nuevo presupuesto'),
              ),
        appBar: AppBar(
          title: Row(
            children: [
              _buildClinicLogo(),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    InkWell(
                      onTap: _openSessionSwitcher,
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Doctor: $_activeDoctorName',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              'Paciente: ${_activePatientName ?? 'Sin paciente'}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _currentIndex,
          onDestinationSelected: (index) => setState(() => _currentIndex = index),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.dashboard_outlined),
              selectedIcon: Icon(Icons.dashboard),
              label: 'Inicio',
            ),
            NavigationDestination(
              icon: Icon(Icons.history_outlined),
              selectedIcon: Icon(Icons.history),
              label: 'Historial',
            ),
            NavigationDestination(
              icon: Icon(Icons.settings_outlined),
              selectedIcon: Icon(Icons.settings),
              label: 'Ajustes',
            ),
          ],
        ),
      ),
    );
  }
}
