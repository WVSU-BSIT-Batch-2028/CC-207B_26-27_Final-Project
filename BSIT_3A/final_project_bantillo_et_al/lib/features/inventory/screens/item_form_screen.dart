// Staff form to add or edit a rentable item (name, type, age group, size,
// price, condition, description, inclusions, photos).
//
// UI audit changes: a failed save keeps the form (#11); after the first
// successful insert the form switches to edit mode, so pressing Save again
// after an error updates the item instead of creating a duplicate; type and
// age group use SegmentedButtons (#21); the price accepts numbers only
// (#16); retiring an item asks for confirmation (#18); live validation
// (#26), FilledButton (#27), shared Loading/Error views (#28), inclusions
// as chips and a discard-changes warning (#40).
//
// Figma "ItemEditorModal": one white card with the fields under labels,
// two columns on wide screens (item type dropdown + age group toggle,
// size dropdown + price), condition, description, inclusions and up to 6
// photos (up to 3 MB each, bigger ones compressed; first = cover); a footer with
// Cancel and Save item. Back / Cancel still ask before discarding (H3).
//
// OWNER: Member 1.

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:orange150_rental/core/widgets/confirm_dialog.dart';
import 'package:orange150_rental/core/theme/app_colors.dart';
import 'package:orange150_rental/core/utils/error_messages.dart';
import 'package:orange150_rental/core/utils/validators.dart';
import 'package:orange150_rental/core/widgets/brand_app_bar.dart';
import 'package:orange150_rental/core/widgets/error_view.dart';
import 'package:orange150_rental/core/widgets/loading_view.dart';
import 'package:orange150_rental/core/widgets/staff_form.dart';
import 'package:orange150_rental/features/inventory/models/item_form_rules.dart';
import 'package:orange150_rental/features/inventory/services/photo_compressor.dart';
import 'package:orange150_rental/shared/models/item.dart';
import 'package:orange150_rental/features/inventory/services/inventory_service.dart';

/// Form for adding or editing a rentable item.
class ItemFormScreen extends StatefulWidget {
  const ItemFormScreen({super.key, this.itemId});

  final String? itemId;

  /// True when an existing item is being edited (not added).
  bool get isEditing => itemId != null;

  @override
  State<ItemFormScreen> createState() => _ItemFormScreenState();
}

/// State for [ItemFormScreen]: form fields, photos and the save flow.
class _ItemFormScreenState extends State<ItemFormScreen> {
  final InventoryService _service = InventoryService();
  final ImagePicker _picker = ImagePicker();

  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _sizeController = TextEditingController();
  final _priceController = TextEditingController();
  final _descriptionController = TextEditingController();

  /// Text box for typing ONE new inclusion (added as a chip, UI audit #40).
  final _inclusionsController = TextEditingController();

  /// The item's inclusions, shown as chips with a remove button.
  final List<String> _inclusions = [];

  /// True once anything was changed; Back then asks before discarding
  /// (UI audit #40).
  bool _dirty = false;

  ItemType _type = ItemType.gown;

  /// The chosen listed size, or null (none yet, or a custom size).
  String? _size;

  /// True when "Other…" is chosen: the size is typed in _sizeController.
  bool _customSize = false;

  /// Dropdown value of the "Other…" choice.
  static const String _otherSize = '__other__';
  AgeGroup _ageGroup = AgeGroup.adult;
  ItemCondition _condition = ItemCondition.available;

  List<String> _existingPhotoUrls = [];
  final List<XFile> _newPhotos = [];

  bool _isLoading = false;
  bool _isSaving = false;

  /// Id of the item being edited. Starts as widget.itemId (null for a new
  /// item) and is set after the first successful insert (duplicate fix).
  late String? _itemId = widget.itemId;

  /// True once the item exists in the database: Save then updates it.
  bool get _isEditing => _itemId != null;

  /// Condition when the form opened, to know if staff are retiring it.
  ItemCondition _originalCondition = ItemCondition.available;

  /// UI audit #11: two separate errors.
  /// [_loadError]: the item could not be loaded (full-screen error + Retry).
  /// [_errorMessage]: saving failed (shown above the Save button; the form
  /// and everything the user typed stay on screen).
  String? _loadError;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();

    if (widget.isEditing) {
      _loadItem();
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _sizeController.dispose();
    _priceController.dispose();
    _descriptionController.dispose();
    _inclusionsController.dispose();
    super.dispose();
  }

  /// Loads the item being edited into the form.
  Future<void> _loadItem() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });

    try {
      final items = await _service.listItems(includeRetired: true);
      final item = items.firstWhere((item) => item.id == widget.itemId);

      if (!mounted) return;

      setState(() {
        _nameController.text = item.name;
        // A size that is not in the list is shown as "Other…".
        if (ItemFormRules.isListedSize(item.size, item.ageGroup)) {
          _size = item.size.trim();
        } else if (item.size.trim().isNotEmpty) {
          _customSize = true;
          _sizeController.text = item.size;
        }
        _priceController.text = item.price.toString();
        _descriptionController.text = item.description;
        _inclusions
          ..clear()
          ..addAll(item.inclusions);

        _type = item.type;
        _ageGroup = item.ageGroup;
        _condition = item.condition;
        _originalCondition = item.condition;
        _existingPhotoUrls = List<String>.from(item.photoUrls);

        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _loadError = friendlyErrorMessage(
          e,
          fallback: 'Could not load this item. Please try again.',
        );
        _isLoading = false;
      });
    }
  }

  /// Adds photos from the gallery: at most [ItemFormRules.maxPhotos] in
  /// total. Photos up to 3 MB are kept; bigger ones are compressed to fit
  /// (PhotoCompressor). Files that are not readable pictures are named in
  /// a snackbar.
  Future<void> _pickPhotos() async {
    final room =
        ItemFormRules.maxPhotos - _existingPhotoUrls.length - _newPhotos.length;
    final messenger = ScaffoldMessenger.of(context);
    if (room <= 0) {
      messenger.showSnackBar(
        const SnackBar(content: Text('An item can have up to 6 photos.')),
      );
      return;
    }
    try {
      final photos = await _picker.pickMultiImage();
      if (!mounted || photos.isEmpty) return;
      if (photos.length > 1 ||
          await photos.first.length() > ItemFormRules.maxPhotoBytes) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Preparing photos...')),
        );
      }

      final accepted = <XFile>[];
      final problems = <String>[];
      for (final photo in photos) {
        if (accepted.length >= room) {
          problems.add('Only 6 photos are allowed; ${photo.name} was skipped.');
          continue;
        }
        // Kept as is up to 3 MB; bigger photos are compressed to fit.
        final prepared = PhotoCompressor.prepare(await photo.readAsBytes());
        if (prepared == null) {
          problems.add(
            '${photo.name} could not be added. Use a JPG, PNG or WebP photo.',
          );
          continue;
        }
        final base = photo.name.contains('.')
            ? photo.name.substring(0, photo.name.lastIndexOf('.'))
            : photo.name;
        accepted.add(
          XFile.fromData(
            prepared.bytes,
            name: '${base.isEmpty ? 'photo' : base}.${prepared.extension}',
            mimeType: prepared.extension == 'jpg'
                ? 'image/jpeg'
                : 'image/${prepared.extension}',
          ),
        );
      }
      messenger.hideCurrentSnackBar();
      if (!mounted) return;
      setState(() {
        _newPhotos.addAll(accepted);
        if (accepted.isNotEmpty) _dirty = true;
      });
      if (problems.isNotEmpty) {
        messenger.showSnackBar(SnackBar(content: Text(problems.join('\n'))));
      }
    } catch (e) {
      if (!mounted) return;

      // UI audit #12: no raw exception text.
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            friendlyErrorMessage(
              e,
              fallback: 'Could not open your photos. Please try again.',
            ),
          ),
        ),
      );
    }
  }

  /// Removes a saved photo at [index] (deleted on save).
  void _removeExistingPhoto(int index) {
    setState(() {
      _existingPhotoUrls.removeAt(index);
    });
  }

  /// Removes a newly picked photo at [index].
  void _removeNewPhoto(int index) {
    setState(() {
      _newPhotos.removeAt(index);
    });
  }

  /// Adds the typed inclusion as a chip (ignores blanks and duplicates).
  void _addInclusion() {
    final value = _inclusionsController.text.trim();
    if (value.isEmpty) return;
    setState(() {
      final exists = _inclusions.any(
        (i) => i.toLowerCase() == value.toLowerCase(),
      );
      if (!exists) _inclusions.add(value);
      _inclusionsController.clear();
      _dirty = true;
    });
  }

  /// The inclusions to save, including text typed but not yet added.
  List<String> _parseInclusions() {
    final pending = _inclusionsController.text.trim();
    return [
      ..._inclusions,
      if (pending.isNotEmpty &&
          !_inclusions.any((i) => i.toLowerCase() == pending.toLowerCase()))
        pending,
    ];
  }

  /// Back with unsaved changes: ask before throwing them away.
  Future<void> _confirmDiscard() async {
    final discard = await showConfirmDialog(
      context,
      title: 'Discard changes?',
      message: 'Your changes to this item have not been saved.',
      cancelLabel: 'Keep editing',
      confirmLabel: 'Discard',
    );
    if (discard == true && mounted) {
      _dirty = false;
      Navigator.of(context).pop();
    }
  }

  /// UI audit #18: asks before retiring, because a retired item leaves the
  /// catalog. Returns true when it is OK to save.
  Future<bool> _confirmRetireIfNeeded() async {
    final retiring =
        _condition == ItemCondition.retired &&
        _originalCondition != ItemCondition.retired;
    if (!retiring) return true;
    final confirmed = await showConfirmDialog(
      context,
      title: 'Retire this item?',
      message:
          'Retired items are hidden from the catalog and cannot be '
          'reserved. You can bring it back later by changing its condition.',
      cancelLabel: 'Keep it',
      confirmLabel: 'Retire item',
    );
    return confirmed == true;
  }

  /// Validates, confirms retiring if needed, then saves the item and photos.
  Future<void> _saveItem() async {
    if (!_formKey.currentState!.validate()) return;
    if (!await _confirmRetireIfNeeded() || !mounted) return;

    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    // Was this a brand-new item when Save was pressed? (for the message)
    final wasNew = !_isEditing;

    try {
      final item = Item(
        id: _itemId ?? '',
        name: _nameController.text.trim(),
        type: _type,
        ageGroup: _ageGroup,
        size: _customSize ? _sizeController.text.trim() : (_size ?? ''),
        price: double.parse(_priceController.text.trim()),
        description: _descriptionController.text.trim(),
        inclusions: _parseInclusions(),
        photoUrls: _existingPhotoUrls,
        condition: _condition,
      );

      Item savedItem;

      if (_isEditing) {
        savedItem = await _service.updateItem(item);
      } else {
        savedItem = await _service.createItem(item);
        // Duplicate fix: remember the new id right away. If a later step
        // (photo upload) fails and staff press Save again, the form is now
        // in edit mode and UPDATES this item instead of inserting a copy.
        _itemId = savedItem.id;
      }

      // Upload new photos one by one. Each uploaded photo moves to
      // _existingPhotoUrls at once, so a retry never uploads it twice.
      for (final photo in List<XFile>.of(_newPhotos)) {
        final Uint8List bytes = await photo.readAsBytes();

        final url = await _service.uploadPhoto(
          itemId: savedItem.id,
          bytes: bytes,
          fileName: photo.name,
        );

        _existingPhotoUrls.add(url);
        _newPhotos.remove(photo);
      }

      // Save the final photo list.
      final updatedItem = Item(
        id: savedItem.id,
        name: item.name,
        type: item.type,
        ageGroup: item.ageGroup,
        size: item.size,
        price: item.price,
        description: item.description,
        inclusions: item.inclusions,
        photoUrls: List<String>.of(_existingPhotoUrls),
        condition: item.condition,
        createdAt: savedItem.createdAt,
      );
      savedItem = await _service.updateItem(updatedItem);
      _originalCondition = savedItem.condition;

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            wasNew ? 'Item added successfully!' : 'Item updated successfully!',
          ),
        ),
      );

      _dirty = false; // saved: leaving no longer needs a warning
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;

      // Shown above the Save button; the form keeps the user's edits.
      // setState also refreshes the photo list and the title ("Edit
      // Item" once a new item was saved).
      setState(() {
        _errorMessage = friendlyErrorMessage(
          e,
          fallback:
              'Could not save this item. Check your connection and '
              'press Save again.',
        );
      });
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  /// "Item photos": count, rules, thumbnails (first = cover) and the
  /// dashed "Add photos" tile.
  Widget _buildPhotoSection() {
    final count = _existingPhotoUrls.length + _newPhotos.length;
    Widget thumb({
      required Widget image,
      required VoidCallback onRemove,
      required bool cover,
    }) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Stack(
          fit: StackFit.expand,
          children: [
            image,
            if (cover)
              Positioned(
                left: 8,
                bottom: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: const Text('Cover', style: TextStyle(fontSize: 11)),
                ),
              ),
            Positioned(
              top: 4,
              right: 4,
              child: IconButton.filledTonal(
                tooltip: 'Remove photo',
                onPressed: _isSaving ? null : onRemove,
                icon: const Icon(Icons.close, size: 18),
              ),
            ),
          ],
        ),
      );
    }

    final tiles = <Widget>[
      for (var i = 0; i < _existingPhotoUrls.length; i++)
        thumb(
          cover: i == 0,
          onRemove: () {
            _dirty = true;
            _removeExistingPhoto(i);
          },
          image: Image.network(
            _existingPhotoUrls[i],
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => const Icon(Icons.broken_image, size: 40),
          ),
        ),
      for (var i = 0; i < _newPhotos.length; i++)
        thumb(
          cover: _existingPhotoUrls.isEmpty && i == 0,
          onRemove: () {
            _dirty = true;
            _removeNewPhoto(i);
          },
          image: FutureBuilder<Uint8List>(
            future: _newPhotos[i].readAsBytes(),
            builder: (context, snapshot) => snapshot.hasData
                ? Image.memory(snapshot.data!, fit: BoxFit.cover)
                : const Center(child: CircularProgressIndicator()),
          ),
        ),
      if (count < ItemFormRules.maxPhotos)
        Semantics(
          button: true,
          label: 'Add photos',
          excludeSemantics: true,
          child: InkWell(
            onTap: _isSaving ? null : _pickPhotos,
            borderRadius: BorderRadius.circular(12),
            child: CustomPaint(
              painter: _DashedBorderPainter(),
              child: const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.add, color: AppColors.maroon),
                    SizedBox(height: 8),
                    Text(
                      'Add photos',
                      style: TextStyle(color: AppColors.maroon, fontSize: 14),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StaffSectionHeading(
          title: 'Item photos',
          subtitle:
              'JPG, PNG, or WebP · up to 3 MB each (bigger photos are made smaller '
              'automatically). The first photo is '
              'the cover.',
          trailing: Text(
            '$count / ${ItemFormRules.maxPhotos} photos',
            style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
          ),
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) => GridView.count(
            crossAxisCount: constraints.maxWidth >= 480 ? 3 : 2,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: 1.4,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            children: tiles,
          ),
        ),
      ],
    );
  }

  /// Size: a dropdown of the sizes for the age group, or "Other…" with a
  /// text field for any other size.
  Widget _sizeField() {
    final sizes = ItemFormRules.sizesFor(_ageGroup);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButtonFormField<String>(
          // Rebuild when the list changes (age group switched).
          key: ValueKey('size-${_ageGroup.name}-$_customSize'),
          initialValue: _customSize ? _otherSize : _size,
          hint: const Text('Choose a size'),
          items: [
            for (final s in sizes) DropdownMenuItem(value: s, child: Text(s)),
            const DropdownMenuItem(value: _otherSize, child: Text('Other…')),
          ],
          validator: (value) => value == null ? 'Choose a size.' : null,
          onChanged: _isSaving
              ? null
              : (value) => setState(() {
                  _customSize = value == _otherSize;
                  _size = _customSize ? null : value;
                  _dirty = true;
                }),
        ),
        if (_customSize) ...[
          const SizedBox(height: 8),
          TextFormField(
            controller: _sizeController,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            textCapitalization: TextCapitalization.characters,
            textInputAction: TextInputAction.next,
            maxLength: 20,
            decoration: const InputDecoration(
              hintText: 'e.g. 40R or 16',
              counterText: '',
            ),
            validator: (value) =>
                (value ?? '').trim().isEmpty ? 'Type the size.' : null,
          ),
        ],
      ],
    );
  }

  /// Figma "ItemEditorModal" layout: a white card (720 px wide at most)
  /// with the fields in two columns on wide screens, then Inclusions and
  /// Item photos. Same validators as before.
  Widget _buildForm() {
    final name = StaffField(
      label: 'Item name',
      required: true,
      child: TextFormField(
        controller: _nameController,
        // UI audit #26: errors show once the field was touched.
        autovalidateMode: AutovalidateMode.onUserInteraction,
        maxLength: ItemFormRules.maxNameLength,
        textCapitalization: TextCapitalization.words,
        textInputAction: TextInputAction.next,
        decoration: const InputDecoration(
          hintText: 'e.g. Ivory Ball Gown',
          counterText: '',
        ),
        validator: (value) =>
            (value ?? '').trim().isEmpty ? 'Item name is required.' : null,
      ),
    );
    final type = StaffField(
      label: 'Item type',
      child: DropdownButtonFormField<ItemType>(
        initialValue: _type,
        items: [
          for (final (t, label) in ItemFormRules.typeOptionsFor(_type))
            DropdownMenuItem(value: t, child: Text(label)),
        ],
        onChanged: _isSaving
            ? null
            : (value) => setState(() {
                if (value != null) _type = value;
              }),
      ),
    );
    final age = StaffField(
      label: 'Age group',
      child: StaffChoiceGroup<AgeGroup>(
        values: AgeGroup.values,
        labelOf: (g) => g.label,
        selected: _ageGroup,
        onChanged: _isSaving
            ? null
            : (g) => setState(() {
                _ageGroup = g;
                // A listed size of the other age group no longer fits.
                if (_size != null && !ItemFormRules.isListedSize(_size!, g)) {
                  _size = null;
                }
                _dirty = true;
              }),
      ),
    );
    final size = StaffField(label: 'Size', required: true, child: _sizeField());
    final price = StaffField(
      label: 'Rental price (₱)',
      required: true,
      child: TextFormField(
        controller: _priceController,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        // UI audit #16: digits and one decimal point (max 2 decimals).
        inputFormatters: Validators.moneyFormatters,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        textInputAction: TextInputAction.next,
        decoration: const InputDecoration(
          prefixText: '₱ ',
          hintText: 'e.g. 2500.00',
        ),
        validator: ItemFormRules.priceError,
      ),
    );
    final condition = StaffField(
      label: 'Condition',
      child: DropdownButtonFormField<ItemCondition>(
        initialValue: _condition,
        items: [
          for (final c in ItemCondition.values)
            DropdownMenuItem(value: c, child: Text(c.label)),
        ],
        onChanged: _isSaving
            ? null
            : (value) => setState(() {
                if (value != null) _condition = value;
              }),
      ),
    );
    final description = StaffField(
      label: 'Description',
      child: TextFormField(
        controller: _descriptionController,
        minLines: 3,
        maxLines: 5,
        maxLength: 500,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(
          hintText: 'Color, fabric, fit, and what makes it special.',
        ),
      ),
    );

    return Form(
      key: _formKey,
      // Any typed change marks the form as changed (discard warning).
      onChanged: () => setState(() => _dirty = true),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Container(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.cardBorder),
                ),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final twoColumns = constraints.maxWidth >= 520;
                    Widget pair(Widget a, Widget b) => twoColumns
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: a),
                              const SizedBox(width: 16),
                              Expanded(child: b),
                            ],
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [a, const SizedBox(height: 16), b],
                          );
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _header(),
                        const SizedBox(height: 20),
                        name,
                        const SizedBox(height: 16),
                        pair(type, age),
                        const SizedBox(height: 16),
                        pair(size, price),
                        const SizedBox(height: 16),
                        condition,
                        const SizedBox(height: 16),
                        description,
                        const SizedBox(height: 8),
                        const Divider(color: AppColors.rowDivider),
                        const SizedBox(height: 16),
                        _inclusionsSection(),
                        const SizedBox(height: 24),
                        const Divider(color: AppColors.rowDivider),
                        const SizedBox(height: 16),
                        _buildPhotoSection(),
                        if (_errorMessage != null) ...[
                          const SizedBox(height: 16),
                          // A failed save keeps the form (UI audit #11).
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(
                                Icons.error_outline,
                                color: AppColors.deepRed,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _errorMessage!,
                                  style: const TextStyle(
                                    color: AppColors.deepRed,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// "Add item" / "Edit item details" with a one-line explanation.
  Widget _header() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _isEditing ? 'Edit item details' : 'Add item',
          style: const TextStyle(color: AppColors.inkDark, fontSize: 24),
        ),
        const SizedBox(height: 4),
        Text(
          _isEditing
              ? 'Update the details, inclusions, and photos for this item.'
              : 'Add the details, inclusions, and photos for the new item.',
          style: const TextStyle(color: AppColors.textMuted, fontSize: 14),
        ),
      ],
    );
  }

  /// The saved inclusion text for [option], or null when not ticked.
  String? _savedFor(InclusionOption option) {
    for (final text in _inclusions) {
      if (ItemFormRules.matchInclusion(text)?.$1 == option) return text;
    }
    return null;
  }

  /// Ticks / unticks [option]; a ticked option with kinds starts on the
  /// first kind.
  void _toggleInclusion(InclusionOption option, bool on) {
    setState(() {
      _inclusions.removeWhere(
        (t) => ItemFormRules.matchInclusion(t)?.$1 == option,
      );
      if (on) {
        _inclusions.add(
          option.textFor(
            option.variants.isEmpty ? null : option.variants.first,
          ),
        );
      }
      _dirty = true;
    });
  }

  /// Changes the kind of a ticked [option].
  void _setInclusionKind(InclusionOption option, String kind) {
    setState(() {
      final i = _inclusions.indexWhere(
        (t) => ItemFormRules.matchInclusion(t)?.$1 == option,
      );
      if (i >= 0) _inclusions[i] = option.textFor(kind);
      _dirty = true;
    });
  }

  /// Inclusions: the accessories of the shop's paper form as checkboxes
  /// (with the kind when it has some), plus "Other" for anything else.
  Widget _inclusionsSection() {
    final custom = [
      for (final t in _inclusions)
        if (ItemFormRules.matchInclusion(t) == null) t,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const StaffSectionHeading(
          title: 'Inclusions',
          subtitle:
              'Tick the accessories included with the rental. Shoe and '
              'long-sleeve sizes are given by the customer at checkout.',
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth >= 520 ? 2 : 1;
            final width = (constraints.maxWidth - (columns - 1) * 12) / columns;
            return Wrap(
              spacing: 12,
              runSpacing: 4,
              children: [
                for (final option in ItemFormRules.inclusionOptions)
                  SizedBox(width: width, child: _inclusionTile(option)),
              ],
            );
          },
        ),
        const SizedBox(height: 12),
        // Anything not on the paper form.
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextFormField(
                controller: _inclusionsController,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.done,
                maxLength: 60,
                onFieldSubmitted: (_) => _addInclusion(),
                decoration: const InputDecoration(
                  hintText: 'Other accessory, e.g. Veil',
                  counterText: '',
                ),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: _isSaving ? null : _addInclusion,
              icon: const Icon(Icons.add, size: 20),
              label: const Text('Add'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 46),
                backgroundColor: const Color(0xFFF5F5F5),
                foregroundColor: AppColors.textOnSoft,
                side: const BorderSide(color: AppColors.outlineSoft),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
          ],
        ),
        if (custom.isNotEmpty) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final inclusion in custom)
                InputChip(
                  label: Text(inclusion),
                  backgroundColor: Colors.white,
                  side: const BorderSide(color: AppColors.outlineSoft),
                  onDeleted: _isSaving
                      ? null
                      : () => setState(() {
                          _inclusions.remove(inclusion);
                          _dirty = true;
                        }),
                  deleteButtonTooltipMessage: 'Remove $inclusion',
                ),
            ],
          ),
        ],
      ],
    );
  }

  /// One accessory checkbox; when ticked and it has kinds, the kinds show
  /// as small choice chips under it.
  Widget _inclusionTile(InclusionOption option) {
    final saved = _savedFor(option);
    final kind = saved == null ? null : ItemFormRules.matchInclusion(saved)?.$2;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CheckboxListTile(
          value: saved != null,
          onChanged: _isSaving
              ? null
              : (v) => _toggleInclusion(option, v ?? false),
          title: Text(option.label, style: const TextStyle(fontSize: 14)),
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: EdgeInsets.zero,
          dense: true,
          activeColor: AppColors.maroon,
        ),
        if (saved != null && option.variants.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(left: 40, bottom: 6),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final v in option.variants)
                  ChoiceChip(
                    label: Text(v),
                    selected: kind == v,
                    onSelected: _isSaving
                        ? null
                        : (_) => _setInclusionKind(option, v),
                    selectedColor: const Color(0xFFF4E8EC),
                    side: BorderSide(
                      color: kind == v
                          ? AppColors.maroon
                          : AppColors.outlineSoft,
                    ),
                    labelStyle: TextStyle(
                      fontSize: 12,
                      color: kind == v
                          ? AppColors.maroon
                          : AppColors.textOnSoft,
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  /// Figma footer: Cancel and the maroon Save item button.
  /// UI audit #27: the app's primary button style (FilledButton).
  Widget _bottomBar() {
    return Material(
      color: const Color(0xFFFDFAFB),
      child: SafeArea(
        top: false,
        child: Container(
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: AppColors.rowDivider)),
          ),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              OutlinedButton(
                // Back: still asks first when something changed (PopScope).
                onPressed: _isSaving
                    ? null
                    : () => Navigator.of(context).maybePop(),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 44),
                  foregroundColor: AppColors.textOnSoft,
                  side: const BorderSide(color: AppColors.outlineSoft),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                child: const Text('Cancel'),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: _isSaving ? null : _saveItem,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 44),
                  backgroundColor: AppColors.maroon,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                child: _isSaving
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Save item'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // UI audit #40: Back with unsaved changes asks first.
    return PopScope(
      canPop: !_dirty || _isSaving,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmDiscard();
      },
      child: Theme(
        data: staffFormTheme(Theme.of(context)),
        child: Scaffold(
          backgroundColor: AppColors.blush, // staff page color (Figma)
          appBar: BrandAppBar(
            title: _isEditing ? 'Edit Item' : 'Add Item',
            backgroundColor: AppColors.maroonDeep, // as on the Dashboard
            showLogo: false, // no hanger mark on staff headers
          ),
          // The footer only while the form is shown.
          bottomNavigationBar: _isLoading || _loadError != null
              ? null
              : _bottomBar(),
          // UI audit #28: the shared loading and error (Retry) views.
          body: _isLoading
              ? const LoadingView(message: 'Loading item...')
              // Only a failed LOAD replaces the form; a failed save does not.
              : _loadError != null
              ? ErrorView(message: _loadError!, onRetry: _loadItem)
              : _buildForm(),
        ),
      ),
    );
  }
}

/// The dashed pink border of the "Add photos" tile.
class _DashedBorderPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(12),
    );
    canvas.drawRRect(rect, Paint()..color = const Color(0xFFFDF8FA));
    final paint = Paint()
      ..color = const Color(0xFFD7B9C2)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    for (final metric in (Path()..addRRect(rect)).computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 10) {
        canvas.drawPath(metric.extractPath(d, d + 6), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorderPainter oldDelegate) => false;
}
