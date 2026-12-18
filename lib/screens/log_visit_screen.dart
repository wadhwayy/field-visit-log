import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../models/visit.dart';
import '../state/visit_controller.dart';
import '../utils/photo_helper.dart';

class LogVisitScreen extends StatefulWidget {
  const LogVisitScreen({super.key, required this.controller});

  final VisitController controller;

  @override
  State<LogVisitScreen> createState() => _LogVisitScreenState();
}

class _LogVisitScreenState extends State<LogVisitScreen> {
  final _formKey = GlobalKey<FormState>();
  final _shopNameController = TextEditingController();
  final _noteController = TextEditingController();

  VisitOutcome _selectedOutcome = VisitOutcome.orderPlaced;
  String? _photoBase64;
  Uint8List? _previewBytes;
  bool _saving = false;
  bool _pickingPhoto = false;

  bool get _hasMobileCamera =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  @override
  void dispose() {
    _shopNameController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _setPhoto(String? encoded) {
    _photoBase64 = encoded;
    if (encoded == null || encoded.isEmpty) {
      _previewBytes = null;
      return;
    }
    try {
      _previewBytes = base64Decode(encoded);
    } catch (_) {
      _previewBytes = null;
    }
  }

  Future<void> _pickPhoto(ImageSource source) async {
    if (_pickingPhoto) return;
    setState(() => _pickingPhoto = true);
    try {
      final encoded = await PhotoHelper.pickShopPhoto(source);
      if (!mounted || encoded == null) return;
      setState(() => _setPhoto(encoded));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not attach photo: $error')),
      );
    } finally {
      if (mounted) setState(() => _pickingPhoto = false);
    }
  }

  Future<void> _attachSamplePhoto() async {
    if (_pickingPhoto) return;
    setState(() => _pickingPhoto = true);
    try {
      final encoded = await PhotoHelper.generateSampleShopPhotoBase64(
        _shopNameController.text,
      );
      if (!mounted) return;
      setState(() => _setPhoto(encoded));
    } finally {
      if (mounted) setState(() => _pickingPhoto = false);
    }
  }

  Future<void> _submit() async {
    if (_saving) return;
    if (!_formKey.currentState!.validate()) return;

    setState(() => _saving = true);
    try {
      await widget.controller.logVisit(
        shopName: _shopNameController.text,
        outcome: _selectedOutcome,
        note: _noteController.text,
        photoBase64: _photoBase64,
      );
      if (!mounted) return;
      Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final previewBytes = _previewBytes;

    return Scaffold(
      appBar: AppBar(title: const Text('Log Shop Visit')),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (!widget.controller.isOnline) ...[
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.amber.shade100,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.cloud_off, color: Colors.amber.shade900),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'No signal right now. This visit will be saved on your phone and synced automatically when signal returns.',
                                style: TextStyle(
                                  color: Colors.amber.shade900,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    TextFormField(
                      key: const Key('shop_name_field'),
                      controller: _shopNameController,
                      textInputAction: TextInputAction.next,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        labelText: 'Shop Name',
                        hintText: 'e.g. Corner Mart, City Center Grocery',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.storefront),
                      ),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Please enter the shop name';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'Outcome',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: VisitOutcome.values.map((outcome) {
                        final selected = outcome == _selectedOutcome;
                        return ChoiceChip(
                          label: Text(outcome.label),
                          selected: selected,
                          onSelected: (_) =>
                              setState(() => _selectedOutcome = outcome),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 20),
                    TextFormField(
                      key: const Key('note_field'),
                      controller: _noteController,
                      maxLines: 3,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        labelText: 'Note',
                        hintText:
                            'Order details, stock status, or follow-up reminder',
                        border: OutlineInputBorder(),
                        alignLabelWithHint: true,
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'Shop Front Photo (Optional)',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (previewBytes != null) ...[
                      Stack(
                        alignment: Alignment.topRight,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Image.memory(
                              previewBytes,
                              height: 160,
                              width: double.infinity,
                              fit: BoxFit.cover,
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.all(8),
                            child: IconButton.filled(
                              onPressed: () =>
                                  setState(() => _setPhoto(null)),
                              icon: const Icon(Icons.close),
                              tooltip: 'Remove photo',
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                    ],
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (_hasMobileCamera)
                          OutlinedButton.icon(
                            onPressed: _pickingPhoto
                                ? null
                                : () => _pickPhoto(ImageSource.camera),
                            icon: const Icon(Icons.camera_alt_outlined),
                            label: const Text('Take Photo'),
                          ),
                        OutlinedButton.icon(
                          onPressed: _pickingPhoto
                              ? null
                              : () => _pickPhoto(ImageSource.gallery),
                          icon: const Icon(Icons.photo_library_outlined),
                          label: const Text('Choose Photo'),
                        ),
                        OutlinedButton.icon(
                          onPressed: _pickingPhoto ? null : _attachSamplePhoto,
                          icon: const Icon(Icons.add_a_photo_outlined),
                          label: const Text('Sample Photo'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: FilledButton.icon(
                  key: const Key('save_visit_button'),
                  onPressed: _saving ? null : _submit,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(50),
                  ),
                  icon: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.save_outlined),
                  label: Text(_saving ? 'Saving...' : 'Save Visit'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
