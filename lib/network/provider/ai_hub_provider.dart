import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:gal/gal.dart';
import 'package:mmb_app/global/native_picker.dart';
import 'package:mmb_app/ui/screens/create_logo_screen.dart';
import 'package:path_provider/path_provider.dart';

import '../../Repository/ai_repository.dart';
import '../../Repository/image_upload_repository.dart';
import '../../Repository/plan_repository.dart';
import '../../core/api/api_endpoints.dart';

class AiHubProvider extends ChangeNotifier {
  AiHubProvider() {
    loadCredits(); // initial call
  }
  // ---------------- CONTENT GENERATOR ----------------

  final TextEditingController promptController = TextEditingController();

  final List<String> suggestions = const [
    'Instagram post for Diwali jewellery sale with 20% off',
    'Product description for a handmade leather wallet',
    'Catchy tagline for my new gym opening',
  ];

  String tone = 'Tone';
  String language = 'Language';
  String generatedContent = '';
  bool isGenerating = false;
  int selectedBottomIndex = 0;
  String? contentErrorMessage;

  int get creditsAvailable => availableCredits;
  int get creditsUsed => creditsPerImage;

  bool get hasGeneratedContent => generatedContent.isNotEmpty;

  void setTone(String value) {
    tone = value;
    notifyListeners();
  }

  void setLanguage(String value) {
    language = value;
    notifyListeners();
  }

  void setPrompt(String value) {
    promptController.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
    notifyListeners();
  }

  void selectSuggestion(String value) {
    setPrompt(value);
  }

  String _languageCode(String value) => switch (value) {
    'Tamil' => 'ta',
    'Hindi' => 'hi',
    _ => 'en',
  };

  /// API accepts only: friendly, professional, festive, bold, funny.
  static const Set<String> _apiTones = {
    'friendly',
    'professional',
    'festive',
    'bold',
    'funny',
  };

  /// Old / extra UI labels -> nearest API tone.
  static const Map<String, String> _toneAlias = {
    'energetic': 'bold',
    'promotional': 'bold',
    'calm': 'friendly',
  };

  /// API wants the tone as its own lowercase field, e.g. "friendly".
  String _toneValue(String? value) {
    final t = (value == null || value == 'Tone')
        ? 'professional'
        : value.trim().toLowerCase();
    if (_apiTones.contains(t)) return t;
    return _toneAlias[t] ?? 'professional';
  }

  /// POST ai/operations/text.content -> poll ai/jobs/{id} -> text.
  /// Shared by the AI Hub content generator and "Help me to write".
  /// Returns null when the request is no longer needed (provider disposed).
  Future<String?> _requestText(
      String prompt,
      String tone,
      String languageCode, {
        bool Function()? isCancelled,
      }) async {
    final start = await AiRepository.instance.generateText(
      prompt: prompt,
      tone: tone,
      language: languageCode,
    );
    if (!start.isSuccess) {
      throw _BgError(start.error?.message ?? 'Unable to start AI job.');
    }
    debugPrint('Text start: ${start.data}');

    final jobId = _jobId(start.data);
    if (jobId.isEmpty) {
      // no job id -> the API returned the text directly
      final direct = _findMap(start.data, (m) => _textOf(m) != null);
      final text = direct == null ? null : _textOf(direct);
      if (text == null) throw const _BgError('Job id not found.');
      return text;
    }
    return _waitForJob(
      jobId,
      isCancelled: isCancelled ?? () => _disposed,
      failureMessage: 'Content generation failed.',
      extract: _textOf,
    );
  }

  Future<void> generateContent() async {
    final idea = promptController.text.trim();
    if (idea.isEmpty || isGenerating) return;

    if (creditsLoaded &&
        !isUnlimitedCredits &&
        availableCredits < creditsPerImage) {
      contentErrorMessage = 'Not enough AI credits.';
      notifyListeners();
      return;
    }

    isGenerating = true;
    contentErrorMessage = null;
    notifyListeners();

    try {
      final output = await _requestText(
        idea,
        _toneValue(tone),
        _languageCode(language),
      );
      if (output == null) return;
      generatedContent = output;
    } on _BgError catch (e) {
      contentErrorMessage = e.message;
    } catch (e, st) {
      debugPrint('Content generation error: $e');
      debugPrintStack(stackTrace: st);
      contentErrorMessage = 'Content generation failed. Please try again.';
    } finally {
      isGenerating = false;
      notifyListeners();
      loadCredits(); // latest balance from the server
    }
  }

  // ---------------- HELP ME TO WRITE (template editor) ----------------

  String helpResult = '';
  bool isHelpGenerating = false;
  String? helpErrorMessage;
  int _helpRun = 0;

  /// CANCEL button: stops waiting for the current help-me-write request.
  void cancelHelpText() {
    if (!isHelpGenerating) return;
    _helpRun++;
    isHelpGenerating = false;
    helpErrorMessage = null;
    notifyListeners();
  }

  /// [refine] = the "This but..." instruction. Returns true on success.
  Future<bool> generateHelpText({
    required String prompt,
    String? toneName,
    String? languageName,
    String? refine,
  }) async {
    final idea = prompt.trim();
    if (idea.isEmpty) {
      helpErrorMessage = 'Please enter what to write.';
      notifyListeners();
      return false;
    }
    if (isHelpGenerating) return false;

    if (creditsLoaded &&
        !isUnlimitedCredits &&
        availableCredits < creditsPerImage) {
      helpErrorMessage = 'Not enough AI credits.';
      notifyListeners();
      return false;
    }

    final isRefine =
        refine != null && refine.trim().isNotEmpty && helpResult.isNotEmpty;

    final run = ++_helpRun;
    isHelpGenerating = true;
    helpErrorMessage = null;
    var ctx = idea;
    if (isRefine) {
      ctx += '\n\nPrevious result: $helpResult\nRewrite it, but: ${refine!.trim()}';
    } else {
      helpResult = '';
    }
    notifyListeners();

    try {
      final output = await _requestText(
        ctx,
        _toneValue(toneName),
        _languageCode(languageName ?? 'English'),
        isCancelled: () => _disposed || run != _helpRun,
      );
      if (output == null || run != _helpRun) return false;
      helpResult = output;
      return true;
    } on _BgError catch (e) {
      if (run == _helpRun) helpErrorMessage = e.message;
      return false;
    } catch (e, st) {
      debugPrint('Help me write error: $e');
      debugPrintStack(stackTrace: st);
      if (run == _helpRun) {
        helpErrorMessage = 'Content generation failed. Please try again.';
      }
      return false;
    } finally {
      if (run == _helpRun) {
        isHelpGenerating = false;
        notifyListeners();
      }
      loadCredits();
    }
  }

  void updateGeneratedContent(String value) {
    generatedContent = value;
    notifyListeners();
  }

  Future<void> regenerateContent() async {
    await generateContent();
  }

  // ---------------- AI CREDITS ----------------

  int availableCredits = 0;
  bool creditsLoaded = false;
  bool isUnlimitedCredits = false;
  final int creditsPerImage = 1;

  /// Credits for one Change Background request.
  static const int changeBgCredits = 5;

  /// Balance is known and not enough for Change Background.
  bool get hasNoChangeBgCredits =>
      creditsLoaded && !isUnlimitedCredits && availableCredits < changeBgCredits;

  /// Text shown on screen: "--" until the API answers.
  String get creditsLabel => !creditsLoaded
      ? '--'
      : isUnlimitedCredits
      ? 'Unlimited'
      : '$availableCredits';

  /// Balance is known and not enough for one more AI action.
  bool get hasNoCredits =>
      creditsLoaded &&
          !isUnlimitedCredits &&
          availableCredits < creditsPerImage;

  /// Plan usage API -> features[key == ai_credits].remaining
  Future<void> loadCredits() async {
    debugPrint('AI credits: calling plan usage API');
    try {
      final result = await PlanRepository.instance.planUsageRaw();
      if (!result.isSuccess) {
        debugPrint('AI credits API failed: ${result.error?.message}');
        return;
      }

      final credit = _findMap(result.data, (m) => m['key'] == 'ai_credits');
      if (credit == null) {
        debugPrint('ai_credits not found: ${result.data}');
        return;
      }

      isUnlimitedCredits = credit['unlimited'] == true;
      availableCredits = int.tryParse('${credit['remaining']}') ?? 0;
      creditsLoaded = true;
      debugPrint('AI credits remaining: $availableCredits');
      notifyListeners();
    } catch (e) {
      debugPrint('AI credits load error: $e');
    }
  }

  // ---------------- IMAGE GENERATOR ----------------

  final TextEditingController promptImageController = TextEditingController();

  String selectedStyle = 'Realistic';
  String selectedRatio = '1:1';
  String selectedImageLanguage = 'English';
  String selectedCategory = 'Promotional';

  bool isGeneratingImage = false;
  String? generatedImageUrl;

  /// Ratio of the image on screen (the chips may change after generating).
  String generatedImageRatio = '1:1';
  String? errorMessage;

  final List<String> styles = const [
    'Realistic',
    'Anime',
    '3D Render',
    'Minimalist',
    'Cinematic',
  ];

  final List<String> ratios = const ['1:1', '4:5', '9:16', '16:9'];

  final List<String> languages = const ['English', 'Tamil', 'Hindi'];

  final List<String> categories = const [
    'Promotional',
    'Social Media',
    'Business',
    'Product',
  ];

  bool get hasGeneratedImage =>
      generatedImageUrl != null && generatedImageUrl!.isNotEmpty;

  void updateImagePrompt(String value) {
    promptImageController.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
    notifyListeners();
  }

  void updateStyle(String? value) {
    if (value == null) return;
    selectedStyle = value;
    notifyListeners();
  }

  void updateRatio(String? value) {
    if (value == null) return;
    selectedRatio = value;
    notifyListeners();
  }

  void updateImageLanguage(String? value) {
    if (value == null) return;
    selectedImageLanguage = value;
    notifyListeners();
  }

  void updateCategory(String? value) {
    if (value == null) return;
    selectedCategory = value;
    notifyListeners();
  }

  void useImageSuggestion(String suggestion) {
    updateImagePrompt(suggestion);
  }

  Future<bool> generateImage() async {
    if (promptImageController.text.trim().isEmpty) {
      errorMessage = 'Please enter an image prompt.';
      notifyListeners();
      return false;
    }

    if (isGeneratingImage) return false;

    // If the balance could not be loaded, let the server decide.
    if (creditsLoaded &&
        !isUnlimitedCredits &&
        availableCredits < creditsPerImage) {
      errorMessage = 'Not enough AI credits.';
      notifyListeners();
      return false;
    }

    isGeneratingImage = true;
    final ratio = selectedRatio;
    errorMessage = null;
    notifyListeners();

    try {
      // 1. POST ai/operations/image.standard
      final start = await AiRepository.instance.generateImage(
        prompt: promptImageController.text.trim(),
        aspectRatio: ratio,
      );
      if (!start.isSuccess) {
        throw _BgError(start.error?.message ?? 'Unable to start AI job.');
      }
      debugPrint('Image start: ${start.data}');

      final jobId = _jobId(start.data);
      if (jobId.isEmpty) throw const _BgError('Job id not found.');

      // 2. GET ai/jobs/{id} until finished
      final output = await _waitForJob(
        jobId,
        isCancelled: () => _disposed,
        failureMessage: 'Image generation failed.',
      );
      if (output == null) return false;

      generatedImageUrl = _fullUrl(output);
      generatedImageRatio = ratio;
      return true;
    } on _BgError catch (e) {
      errorMessage = e.message;
      return false;
    } catch (e, stackTrace) {
      debugPrint('Image generation error: $e');
      debugPrintStack(stackTrace: stackTrace);
      errorMessage = 'Image generation failed. Please try again.';
      return false;
    } finally {
      isGeneratingImage = false;
      notifyListeners();
      loadCredits(); // latest balance from the server
    }
  }

  Future<bool> regenerateImage() async {
    return generateImage();
  }

  // ---------------- REMOVE BACKGROUND ----------------

  File? selectedBgImage;
  File? removedBgImage;
  bool isRemovingBackground = false;
  String? bgErrorMessage;

  final ImagePicker _imagePicker = ImagePicker();

  Future<void> pickBackgroundImage({
    ImageSource source = ImageSource.gallery,
  }) async {
    try {
      bgErrorMessage = null;

      final XFile? pickedFile = await _imagePicker.pickImage(
        source: source,
        imageQuality: 100,
      );

      if (pickedFile == null) return;

      selectedBgImage = File(pickedFile.path);
      removedBgImage = null;
      changeBgError = null;

      notifyListeners();
    } catch (e) {
      bgErrorMessage = 'Unable to select image.';
      notifyListeners();
    }
  }

  void clearBackgroundImage() {
    selectedBgImage = null;
    removedBgImage = null;
    bgErrorMessage = null;
    changeBgError = null;
    notifyListeners();
  }

  /// Shown on the button: "UPLOADING IMAGE..." / "REMOVING BACKGROUND..."
  String bgStatus = '';

  /// Credits for one background removal (from GET ai/operations).
  int? bgCredits;

  Future<void> loadAiOperations() async {
    try {
      final result = await AiRepository.instance.operations();
      if (!result.isSuccess) return;
      debugPrint('AI operations: ${result.data}');

      final op = _findMap(
        result.data,
            (m) => m.values.any((v) => v == 'ai_bg_remover'),
      );
      final cost =
          op?['credits'] ?? op?['credit_cost'] ?? op?['credits_required'];
      bgCredits = int.tryParse('${cost ?? ''}');
      notifyListeners();
    } catch (e) {
      debugPrint('AI operations error: $e');
    }
  }

  /// upload (presign -> PUT -> confirm) -> ai_bg_remover -> poll job
  Future<bool> removeImageBackground() async {
    final image = selectedBgImage;
    if (image == null) {
      bgErrorMessage = 'Please select an image first.';
      notifyListeners();
      return false;
    }

    if (isRemovingBackground) return false;

    if (hasNoCredits) {
      bgErrorMessage = 'Not enough AI credits.';
      notifyListeners();
      return false;
    }

    isRemovingBackground = true;
    removedBgImage = null;
    bgErrorMessage = null;
    bgStatus = 'UPLOADING IMAGE...';
    notifyListeners();

    try {
      if (await image.length() > 10 * 1024 * 1024) {
        throw const _BgError('Image must be smaller than 10MB.');
      }

      // 1. uploads/presign -> S3 PUT -> uploads/confirm
      final upload = await _uploadBgImage(image);

      // 2. the API wants the GUID of the upload: take it from the confirm
      //    response, otherwise from uploads?slot=media_library
      var uploadUid = _uploadUid(upload.data, upload.key);
      if (uploadUid.isEmpty) {
        final library = await AiRepository.instance.mediaLibrary();
        debugPrint('BG library: ${library.data}');
        uploadUid = _uploadUid(library.data, upload.key);
      }
      if (uploadUid.isEmpty) {
        throw const _BgError('Uploaded image id not found.');
      }
      if (_isStale(image)) return false;

      // 3. ai/operations/ai_bg_remover
      bgStatus = 'REMOVING BACKGROUND...';
      notifyListeners();

      final start = await AiRepository.instance.removeBackground(uploadUid);
      if (!start.isSuccess) {
        throw _BgError(start.error?.message ?? 'Unable to start AI job.');
      }
      debugPrint('BG remove start: ${start.data}');

      final jobId = _jobId(start.data);
      if (jobId.isEmpty) throw const _BgError('Job id not found.');

      // 4. jobs/{id} until finished
      final output = await _waitForJob(
        jobId,
        isCancelled: () => _isStale(image),
        failureMessage: 'Background removal failed.',
      );
      if (output == null) return false;

      // 5. download the transparent PNG
      final file = await _downloadResult(output);
      if (_isStale(image)) return false;

      removedBgImage = file;
      return true;
    } on _BgError catch (e) {
      if (!_isStale(image)) bgErrorMessage = e.message;
      return false;
    } catch (e, stackTrace) {
      debugPrint('Background removal error: $e');
      debugPrintStack(stackTrace: stackTrace);
      if (!_isStale(image)) bgErrorMessage = 'Background removal failed.';
      return false;
    } finally {
      isRemovingBackground = false;
      bgStatus = '';
      notifyListeners();
      loadCredits();
    }
  }

  // ---------------- CHANGE BACKGROUND ----------------

  bool isChangingBg = false;
  String? changeBgError;

  /// Shown on the button: "UPLOADING IMAGE..." / "CHANGING BACKGROUND..."
  String changeBgStatus = '';

  /// upload -> image.product_background -> poll job -> download.
  /// Returns the new image, or null on failure (see [changeBgError]).
  Future<File?> changeBackground({
    required File image,
    required String prompt,
    required String style,
    required String aspectRatio,
  }) async {
    if (isChangingBg) return null;

    if (hasNoChangeBgCredits) {
      changeBgError = 'Not enough AI credits.';
      notifyListeners();
      return null;
    }

    isChangingBg = true;
    changeBgError = null;
    changeBgStatus = 'UPLOADING IMAGE...';
    notifyListeners();

    try {
      if (await image.length() > 10 * 1024 * 1024) {
        throw const _BgError('Image must be smaller than 10MB.');
      }

      // 1. upload and get the GUID of the upload
      final upload = await _uploadBgImage(image);
      var uploadUid = _uploadUid(upload.data, upload.key);
      if (uploadUid.isEmpty) {
        final library = await AiRepository.instance.mediaLibrary();
        uploadUid = _uploadUid(library.data, upload.key);
      }
      if (uploadUid.isEmpty) {
        throw const _BgError('Uploaded image id not found.');
      }
      if (_disposed) return null;

      // 2. POST ai/operations/image.product_background
      changeBgStatus = 'CHANGING BACKGROUND...';
      notifyListeners();

      // The API has no style field, so the style goes inside the prompt.
      final start = await AiRepository.instance.changeBackground(
        productImage: uploadUid,
        prompt: '$prompt. Style: $style.',
        aspectRatio: aspectRatio,
      );
      if (!start.isSuccess) {
        throw _BgError(start.error?.message ?? 'Unable to start AI job.');
      }
      debugPrint('Change BG start: ${start.data}');

      final jobId = _jobId(start.data);
      if (jobId.isEmpty) throw const _BgError('Job id not found.');

      // 3. jobs/{id} until finished
      final output = await _waitForJob(
        jobId,
        isCancelled: () => _disposed,
        failureMessage: 'Background change failed.',
      );
      if (output == null) return null;

      // 4. download the result
      return await _downloadResult(output, prefix: 'ai_background');
    } on _BgError catch (e) {
      changeBgError = e.message;
      return null;
    } catch (e, stackTrace) {
      debugPrint('Change background error: $e');
      debugPrintStack(stackTrace: stackTrace);
      changeBgError = 'Background change failed.';
      return null;
    } finally {
      isChangingBg = false;
      changeBgStatus = '';
      notifyListeners();
      loadCredits();
    }
  }

  /// The user left the page or picked / cleared the image meanwhile.
  bool _isStale(File image) => _disposed || selectedBgImage != image;

  Future<({String key, dynamic data})> _uploadBgImage(File image) async {
    final decoded = await decodeImageFromList(await image.readAsBytes());
    final width = decoded.width;
    final height = decoded.height;
    decoded.dispose();

    final result = await MediaUploadRepository.instance.uploadImageAndConfirm(
      imageFile: image,
      filename: image.path.split(Platform.pathSeparator).last,
      width: width,
      height: height,
      slot: 'media_library',
    );

    String? key;
    String? error;
    dynamic body;

    await result.when(
      success: (data) async {
        debugPrint('BG upload: $data');
        body = data;
        key = _findMap(
          data,
              (m) => '${m['key'] ?? ''}'.isNotEmpty,
        )?['key']?.toString();
      },
      failure: (e) => error = e.message,
    );

    if (key == null) throw _BgError(error ?? 'Image upload failed.');
    return (key: key!, data: body);
  }

  static final RegExp _guid = RegExp(
    r'^[0-9a-fA-F]{8}-([0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12}$',
  );

  /// GUID of the upload whose record contains [key] ('' if not found).
  String _uploadUid(dynamic body, String key) {
    String idOf(Map m) {
      for (final name in const ['upload_uid', 'uid', 'uuid', 'id']) {
        final value = '${m[name] ?? ''}';
        if (_guid.hasMatch(value)) return value;
      }
      return '';
    }

    final record = _findMap(
      body,
          (m) =>
      idOf(m).isNotEmpty &&
          m.values.any((v) => v is String && v.contains(key)),
    );
    if (record != null) return idOf(record);

    // response with an explicit upload_uid but without the key
    final direct = _findMap(
      body,
          (m) => _guid.hasMatch('${m['upload_uid'] ?? ''}'),
    );
    return '${direct?['upload_uid'] ?? ''}';
  }

  String _jobId(dynamic body) {
    final map =
        _findMap(body, (m) => m['job_uid'] != null || m['job_id'] != null) ??
            _findMap(body, (m) => m['uid'] != null || m['id'] != null);
    if (map == null) return '';
    return '${map['job_uid'] ?? map['job_id'] ?? map['uid'] ?? map['id']}';
  }

  /// Polls every 2 seconds (max 2 minutes). Returns the output url / key
  /// (or text, when [extract] is given), or null when the request is no
  /// longer needed.
  Future<String?> _waitForJob(
      String jobId, {
        required bool Function() isCancelled,
        required String failureMessage,
        String? Function(Map job)? extract,
      }) async {
    for (var i = 0; i < 60; i++) {
      await Future<void>.delayed(const Duration(seconds: 2));
      if (isCancelled()) return null;

      final result = await AiRepository.instance.job(jobId);
      if (!result.isSuccess) {
        throw _BgError(result.error?.message ?? 'Unable to check the job.');
      }
      debugPrint('AI job: ${result.data}');

      final job = _findMap(result.data, (m) => m['status'] is String);
      final status = '${job?['status'] ?? ''}'.toLowerCase();

      if (const ['failed', 'error', 'cancelled'].contains(status)) {
        throw _BgError('${job?['error_message'] ?? failureMessage}');
      }
      if (const [
        'completed',
        'complete',
        'succeeded',
        'success',
        'done',
      ].contains(status)) {
        final output = (extract ?? _outputOf)(job!);
        if (output == null) throw const _BgError('Result not found.');
        return output;
      }
    }
    throw const _BgError('Timed out. Please try again.');
  }

  /// Result image of a finished job: looks only at output / result fields,
  /// so the input image is never picked.
  String? _outputOf(Map job) {
    for (final name in const [
      'output_url',
      'result_url',
      'output_s3_key',
      'result_s3_key',
      'output',
      'outputs',
      'result',
      'results',
    ]) {
      final found = _firstImage(job[name]);
      if (found != null) return found;
    }
    return null;
  }

  String? _firstImage(dynamic value) {
    if (value is String) {
      final path = value.split('?').first.toLowerCase();
      final isImage = RegExp(r'\.(png|jpe?g|webp)$').hasMatch(path);
      return value.startsWith('http') || isImage ? value : null;
    }
    final children = value is Map
        ? value.values
        : (value is List ? value : const []);
    for (final child in children) {
      final found = _firstImage(child);
      if (found != null) return found;
    }
    return null;
  }

  /// Text result of a finished text job (caption / post copy).
  String? _textOf(Map job) {
    for (final name in const [
      'output_text',
      'result_text',
      'text',
      'output',
      'outputs',
      'result',
      'results',
      'content',
    ]) {
      final found = _firstText(job[name]);
      if (found != null) return found;
    }
    return null;
  }

  String? _firstText(dynamic value) {
    if (value is String) {
      final v = value.trim();
      return v.isEmpty ? null : v;
    }
    if (value is Map) {
      for (final k in const ['text', 'content', 'message', 'caption', 'body']) {
        final found = _firstText(value[k]);
        if (found != null) return found;
      }
      for (final child in value.values) {
        final found = _firstText(child);
        if (found != null) return found;
      }
    }
    if (value is List) {
      for (final child in value) {
        final found = _firstText(child);
        if (found != null) return found;
      }
    }
    return null;
  }

  /// First map (depth first) matching [test].
  Map? _findMap(dynamic value, bool Function(Map) test) {
    if (value is Map && test(value)) return value;
    final children = value is Map
        ? value.values
        : (value is List ? value : const []);
    for (final child in children) {
      final found = _findMap(child, test);
      if (found != null) return found;
    }
    return null;
  }

  /// API may return a full url or only the S3 key.
  String _fullUrl(String output) => output.startsWith('http')
      ? output
      : '${ApiEndpoints.cdnImageUrl}/$output';

  Future<File> _downloadResult(
      String output, {
        String prefix = 'bg_removed',
      }) async {
    final url = _fullUrl(output);

    final client = HttpClient();
    try {
      final request = await client.getUrl(Uri.parse(url));
      final response = await request.close();
      if (response.statusCode != 200) {
        throw _BgError('Unable to load result (${response.statusCode}).');
      }
      final bytes = await consolidateHttpClientResponseBytes(response);
      final dir = await getTemporaryDirectory();
      final file = File(
        '${dir.path}/${prefix}_${DateTime.now().millisecondsSinceEpoch}'
            '.${_imageExtension(bytes)}',
      );
      return file.writeAsBytes(bytes, flush: true);
    } finally {
      client.close();
    }
  }

  // ---------------- DOWNLOAD (save to gallery) ----------------

  bool isDownloading = false;

  /// Saves the background removed image. Returns true on success.
  Future<bool> downloadRemovedBackground() async {
    final image = removedBgImage;
    if (image == null) {
      bgErrorMessage = 'No processed image available.';
      notifyListeners();
      return false;
    }
    if (isDownloading) return false;

    isDownloading = true;
    bgErrorMessage = null;
    notifyListeners();

    try {
      await _saveToGallery(image);
      return true;
    } catch (e) {
      debugPrint('Save to gallery error: $e');
      bgErrorMessage = 'Unable to save the image.';
      return false;
    } finally {
      isDownloading = false;
      notifyListeners();
    }
  }

  /// Saves any local image to the gallery. Returns true on success.
  Future<bool> saveImage(File image) async {
    try {
      await _saveToGallery(image);
      return true;
    } catch (e) {
      debugPrint('Save to gallery error: $e');
      return false;
    }
  }

  /// Downloads the generated image and saves it. Returns true on success.
  Future<bool> downloadGeneratedImage() async {
    final url = generatedImageUrl;
    if (url == null || url.isEmpty) {
      errorMessage = 'No generated image available.';
      notifyListeners();
      return false;
    }
    if (isDownloading) return false;

    isDownloading = true;
    errorMessage = null;
    notifyListeners();

    try {
      final file = await _downloadResult(url, prefix: 'ai_image');
      await _saveToGallery(file);
      return true;
    } on _BgError catch (e) {
      errorMessage = e.message;
      return false;
    } catch (e) {
      debugPrint('Save to gallery error: $e');
      errorMessage = 'Unable to save the image.';
      return false;
    } finally {
      isDownloading = false;
      notifyListeners();
    }
  }

  /// Permission is asked only on Android 10 and below.
  Future<void> _saveToGallery(File image) async {
    if (!await Gal.hasAccess()) {
      if (!await Gal.requestAccess()) {
        throw Exception('Gallery access denied');
      }
    }
    await Gal.putImage(image.path);
  }

  /// File type from the first bytes, so the saved file has the right name.
  String _imageExtension(Uint8List bytes) {
    if (bytes.length > 2 && bytes[0] == 0xFF && bytes[1] == 0xD8) return 'jpg';
    if (bytes.length > 12 &&
        String.fromCharCodes(bytes.sublist(8, 12)) == 'WEBP') {
      return 'webp';
    }
    return 'png';
  }

  void clearImageResult() {
    generatedImageUrl = null;
    errorMessage = null;
    notifyListeners();
  }

  // ---------------- TEXT TO VOICE ----------------

  final TextEditingController textToVoiceController = TextEditingController();
  final FlutterTts _flutterTts = FlutterTts();

  String voiceLanguage = 'English';
  String voiceGender = 'Male';
  String voiceStyle = 'Energetic';
  bool isConvertingVoice = false;
  bool isSpeakingVoice = false;
  String? voiceErrorMessage;
  bool hasVoiceResult = false;

  final List<String> voiceLanguages = const ['English', 'Tamil', 'Hindi'];
  final List<String> voiceGenders = const ['Male', 'Female'];
  final List<String> voiceStyles = const [
    'Energetic',
    'Calm',
    'Friendly',
    'Professional',
  ];

  void setVoiceLanguage(String? value) {
    if (value == null) return;
    voiceLanguage = value;
    notifyListeners();
  }

  void setVoiceGender(String? value) {
    if (value == null) return;
    voiceGender = value;
    notifyListeners();
  }

  void setVoiceStyle(String? value) {
    if (value == null) return;
    voiceStyle = value;
    notifyListeners();
  }

  void setVoiceText(String value) {
    voiceErrorMessage = null;
    hasVoiceResult = false;
    notifyListeners();
  }

  Future<bool> generateVoice() async {
    final text = textToVoiceController.text.trim();
    if (text.isEmpty) {
      voiceErrorMessage = 'Please enter text to convert to voice.';
      notifyListeners();
      return false;
    }
    if (isConvertingVoice) return false;

    isConvertingVoice = true;
    voiceErrorMessage = null;
    notifyListeners();

    try {
      await _flutterTts.stop();
      final locale = switch (voiceLanguage) {
        'Tamil' => 'ta-IN',
        'Hindi' => 'hi-IN',
        _ => 'en-US',
      };
      await _flutterTts.setLanguage(locale);
      await _flutterTts.setSpeechRate(switch (voiceStyle) {
        'Calm' => 0.38,
        'Professional' => 0.45,
        'Friendly' => 0.48,
        _ => 0.55,
      });
      await _flutterTts.setPitch(voiceGender == 'Female' ? 1.25 : 0.85);
      _flutterTts.setStartHandler(() {
        isSpeakingVoice = true;
        notifyListeners();
      });
      _flutterTts.setCompletionHandler(() {
        isSpeakingVoice = false;
        notifyListeners();
      });
      _flutterTts.setCancelHandler(() {
        isSpeakingVoice = false;
        notifyListeners();
      });
      _flutterTts.setErrorHandler((message) {
        isSpeakingVoice = false;
        voiceErrorMessage = 'Voice playback failed: $message';
        notifyListeners();
      });

      hasVoiceResult = true;
      await _flutterTts.speak(text);
      return true;
    } catch (e) {
      voiceErrorMessage = 'Unable to convert text to voice: $e';
      hasVoiceResult = false;
      return false;
    } finally {
      isConvertingVoice = false;
      notifyListeners();
    }
  }

  Future<void> playVoice() async {
    final text = textToVoiceController.text.trim();
    if (text.isEmpty) return;
    if (isSpeakingVoice) {
      await _flutterTts.stop();
      isSpeakingVoice = false;
      notifyListeners();
    } else {
      await generateVoice();
    }
  }

  Future<void> stopVoice() async {
    try {
      await _flutterTts.stop();
    } catch (e) {
      debugPrint('TTS stop error: $e');
    }
  }

  Future<void> regenerateVoice() async {
    await generateVoice();
  }

  Future<void> downloadVoice() async {
    voiceErrorMessage =
    'To download an audio file, connect a TTS API that returns an audio file URL.';
    notifyListeners();
  }

  // ---------------- LOGO GENERATOR ----------------

  final TextEditingController logoTaglineController = TextEditingController();

  String logoBusinessName = '';
  String logoCategory = '';
  bool generateTaglineWithAi = false;
  bool isGeneratingLogo = false;
  String? generatedLogoUrl;
  String? logoErrorMessage;

  /// "Logo type" (choose 2)
  final List<String> logoTypes = const [
    'Wordmark',
    'Lettermark / Monogram',
    'Abstract',
    'Symbol',
    'Mascot',
    'Emblem',
    'Combination Mark',
  ];

  /// "Visual style" (choose 2)
  final List<String> logoStyles = const [
    'Corporate',
    'Classic',
    'Vintage',
    'Minimal',
    'Modern',
  ];

  final List<LogoColorOption> logoColors = const [
    LogoColorOption('Black', Color(0xFF212121), Color(0xFF757575)),
    LogoColorOption('Blue', Color(0xFF1E88E5), Color(0xFF64B5F6)),
    LogoColorOption('Purple', Color(0xFF6A1B9A), Color(0xFFAB47BC)),
    LogoColorOption('Pink', Color(0xFFD81B60), Color(0xFFF48FB1)),
    LogoColorOption('Red', Color(0xFFE53935), Color(0xFFEF9A9A)),
    LogoColorOption('Yellow', Color(0xFFFBC02D), Color(0xFFFFF176)),
    LogoColorOption('Orange', Color(0xFFEF6C00), Color(0xFFFFB74D)),
    LogoColorOption('Green', Color(0xFF7CB342), Color(0xFFC5E1A5)),
    LogoColorOption('Teal', Color(0xFF00ACC1), Color(0xFF80DEEA)),
    LogoColorOption('Brown', Color(0xFF8D6E63), Color(0xFFD7B98E)),
  ];

  final List<String> selectedLogoTypes = [];
  final List<String> selectedLogoStyles = [];
  final List<String> selectedLogoColors = [];

  static const int logoPickLimit = 2;

  /// Generate button is active only after 2 logo types, 2 visual styles
  /// and 2 brand colors are selected.
  bool get canGenerateLogo =>
      selectedLogoTypes.length == logoPickLimit &&
          selectedLogoStyles.length == logoPickLimit &&
          selectedLogoColors.length == logoPickLimit;

  void setLogoBusinessInfo({required String name, required String category}) {
    logoBusinessName = name;
    logoCategory = category;
    notifyListeners();
  }

  void setGenerateTaglineWithAi(bool? value) {
    generateTaglineWithAi = value ?? false;
    notifyListeners();
  }

  /// Max 2 logo types. Selected one-a thirumba tap pannina remove aagum.
  void toggleLogoType(String type) {
    if (selectedLogoTypes.contains(type)) {
      selectedLogoTypes.remove(type);
      logoErrorMessage = null;
    } else if (selectedLogoTypes.length >= logoPickLimit) {
      logoErrorMessage = 'You can choose up to 2 logo types.';
    } else {
      selectedLogoTypes.add(type);
      logoErrorMessage = null;
    }
    notifyListeners();
  }

  /// Max 2 visual styles.
  void toggleLogoStyle(String style) {
    if (selectedLogoStyles.contains(style)) {
      selectedLogoStyles.remove(style);
      logoErrorMessage = null;
    } else if (selectedLogoStyles.length >= 2) {
      logoErrorMessage = 'You can choose up to 2 styles.';
    } else {
      selectedLogoStyles.add(style);
      logoErrorMessage = null;
    }
    notifyListeners();
  }

  /// Max 2 colors.
  void toggleLogoColor(String color) {
    if (selectedLogoColors.contains(color)) {
      selectedLogoColors.remove(color);
      logoErrorMessage = null;
    } else if (selectedLogoColors.length >= 2) {
      logoErrorMessage = 'You can choose up to 2 colors.';
    } else {
      selectedLogoColors.add(color);
      logoErrorMessage = null;
    }
    notifyListeners();
  }

  String _logoPrompt() {
    final tagline = logoTaglineController.text.trim();
    final b = StringBuffer(
      'Professional logo design for a business named "$logoBusinessName"',
    );
    if (logoCategory.isNotEmpty) b.write(' in the $logoCategory category');
    b.write('. ');
    if (selectedLogoTypes.isNotEmpty) {
      b.write('Logo type: ${selectedLogoTypes.join(', ')}. ');
    }
    if (selectedLogoStyles.isNotEmpty) {
      b.write('Visual style: ${selectedLogoStyles.join(', ')}. ');
    }
    if (selectedLogoColors.isNotEmpty) {
      b.write('Brand colors: ${selectedLogoColors.join(', ')}. ');
    }
    if (tagline.isNotEmpty) {
      b.write('Include the tagline "$tagline". ');
    } else if (generateTaglineWithAi) {
      b.write('Create a short catchy tagline and include it. ');
    }
    b.write('Clean vector look, white background, centered, no mockup.');
    return b.toString();
  }

  Future<bool> generateLogo() async {
    if (logoBusinessName.trim().isEmpty) {
      logoErrorMessage = 'Business name not found.';
      notifyListeners();
      return false;
    }
    if (selectedLogoTypes.length < logoPickLimit) {
      logoErrorMessage = 'Please choose 2 logo types.';
      notifyListeners();
      return false;
    }
    if (selectedLogoStyles.length < logoPickLimit) {
      logoErrorMessage = 'Please choose 2 visual styles.';
      notifyListeners();
      return false;
    }
    if (selectedLogoColors.length < logoPickLimit) {
      logoErrorMessage = 'Please choose 2 brand colors.';
      notifyListeners();
      return false;
    }
    if (isGeneratingLogo) return false;

    if (creditsLoaded &&
        !isUnlimitedCredits &&
        availableCredits < creditsPerImage) {
      logoErrorMessage = 'Not enough AI credits.';
      notifyListeners();
      return false;
    }

    isGeneratingLogo = true;
    logoErrorMessage = null;
    generatedLogoUrl = null;
    notifyListeners();

    try {
      final start = await AiRepository.instance.generateImage(
        prompt: _logoPrompt(),
        aspectRatio: '1:1',
      );
      if (!start.isSuccess) {
        throw _BgError(start.error?.message ?? 'Unable to start AI job.');
      }

      final jobId = _jobId(start.data);
      if (jobId.isEmpty) throw const _BgError('Job id not found.');

      final output = await _waitForJob(
        jobId,
        isCancelled: () => _disposed,
        failureMessage: 'Logo generation failed.',
      );
      if (output == null) return false;

      generatedLogoUrl = _fullUrl(output);
      return true;
    } on _BgError catch (e) {
      logoErrorMessage = e.message;
      return false;
    } catch (e, st) {
      debugPrint('Logo generation error: $e');
      debugPrintStack(stackTrace: st);
      logoErrorMessage = 'Logo generation failed. Please try again.';
      return false;
    } finally {
      isGeneratingLogo = false;
      notifyListeners();
      loadCredits();
    }
  }

  // ---------------- BOTTOM NAVIGATION ----------------

  void selectBottomItem(int index) {
    selectedBottomIndex = index;
    notifyListeners();
  }

  bool _disposed = false;

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    promptController.dispose();
    promptImageController.dispose();
    textToVoiceController.dispose();
    logoTaglineController.dispose();
    _flutterTts.stop();
    super.dispose();
  }
}

class _BgError implements Exception {
  const _BgError(this.message);

  final String message;
}