import 'dart:async';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import '../../api_client.dart';
import '../../widgets.dart';

class BookingDetailScreen extends StatefulWidget {
  final int bookingId;
  const BookingDetailScreen({super.key, required this.bookingId});

  @override
  State<BookingDetailScreen> createState() => _BookingDetailScreenState();
}

class _BookingDetailScreenState extends State<BookingDetailScreen> {
  Map<String, dynamic>? _booking;
  List<Map<String, dynamic>> _messages = [];
  bool _loading = true;
  bool _acting = false;
  Timer? _locationTimer;
  final _otpController = TextEditingController();
  final _messageController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _locationTimer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final result = await ApiClient().get('/bookings/${widget.bookingId}');
      final booking = result['booking'] as Map<String, dynamic>;
      setState(() => _booking = booking);
      if (['assigned', 'in_progress', 'completed'].contains(booking['status'])) {
        _loadMessages();
      }
      _maybeStartLocationPings();
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadMessages() async {
    try {
      final result = await ApiClient().get('/bookings/${widget.bookingId}/messages');
      if (mounted) setState(() => _messages = List<Map<String, dynamic>>.from(result['messages'] as List));
    } catch (_) {
      // Non-fatal -- the rest of the booking detail still renders.
    }
  }

  void _maybeStartLocationPings() {
    _locationTimer?.cancel();
    if (_booking?['status'] != 'in_progress') return;
    _pingLocationOnce();
    _locationTimer = Timer.periodic(const Duration(seconds: 45), (_) => _pingLocationOnce());
  }

  Future<void> _pingLocationOnce() async {
    try {
      final permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        await Geolocator.requestPermission();
      }
      final position = await Geolocator.getCurrentPosition(desiredAccuracy: LocationAccuracy.medium);
      await ApiClient().post('/provider/location-ping', {'lat': position.latitude, 'lng': position.longitude});
    } catch (_) {
      // Best-effort -- a missed ping just means the customer's distance
      // reading is a little stale, nothing to surface here.
    }
  }

  Future<void> _call(Future<Map<String, dynamic>> Function() action, {String? successMessage}) async {
    setState(() => _acting = true);
    try {
      await action();
      if (successMessage != null && mounted) showSuccess(context, successMessage);
      await _load();
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _acting = false);
    }
  }

  Future<void> _sendMessage() async {
    final text = _messageController.text.trim();
    if (text.isEmpty) return;
    _messageController.clear();
    try {
      final result = await ApiClient().post('/bookings/${widget.bookingId}/messages', {'message': text});
      setState(() => _messages = List<Map<String, dynamic>>.from(result['messages'] as List));
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading || _booking == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final b = _booking!;
    final status = b['status'] as String;
    final price = double.parse('${b['price']}');
    final discount = double.parse('${b['discount_amount'] ?? 0}');

    return Scaffold(
      appBar: AppBar(title: Text('Job #${b['id']}')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Expanded(child: Text(b['service_name'] as String, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold))),
              StatusBadge(status: status),
            ]),
            const SizedBox(height: 4),
            Text(b['category_name'] as String, style: const TextStyle(color: Colors.grey)),
            const SizedBox(height: 16),
            SectionCard(title: 'Schedule', children: [
              _row('Date', '${b['scheduled_date']}'),
              _row('Time slot', '${b['scheduled_time_slot']}'),
              _row('Job value', formatMoney(price - discount)),
              if ((b['notes'] as String?)?.isNotEmpty == true) _row('Notes', b['notes'] as String),
            ]),
            SectionCard(title: 'Address', children: [
              Text('${b['address_label']}\n${b['line1']}${(b['line2'] as String? ?? '').isNotEmpty ? ', ${b['line2']}' : ''}\n${b['city']}, ${b['state']} - ${b['pincode']}'),
            ]),
            SectionCard(title: 'Customer', children: [
              _row('Name', '${b['customer_name']}'),
              _row('Phone', '${b['customer_phone']}'),
            ]),

            if ((b['before_photo_path'] != null) || (b['after_photo_path'] != null))
              SectionCard(title: 'Job photos', children: [
                Row(children: [
                  if (b['before_photo_path'] != null) _photoThumb(b['before_photo_path'] as String, 'Before'),
                  if (b['before_photo_path'] != null && b['after_photo_path'] != null) const SizedBox(width: 12),
                  if (b['after_photo_path'] != null) _photoThumb(b['after_photo_path'] as String, 'After'),
                ]),
              ]),

            if (status == 'offered')
              Row(children: [
                Expanded(child: _actionButton('Accept', primaryColor, () => _call(() => ApiClient().post('/provider/jobs/${b['id']}/accept'), successMessage: 'Job accepted.'))),
                const SizedBox(width: 12),
                Expanded(child: OutlinedButton(onPressed: _acting ? null : () => _call(() => ApiClient().post('/provider/jobs/${b['id']}/reject')), child: const Text('Decline'))),
              ]),

            if (status == 'assigned') ...[
              SectionCard(title: 'Start the job', children: [
                const Text('Ask the customer for their start code.'),
                const SizedBox(height: 8),
                TextField(
                  controller: _otpController,
                  keyboardType: TextInputType.number,
                  maxLength: 4,
                  decoration: const InputDecoration(labelText: 'Start code', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 12),
                _actionButton('Start Job', primaryColor, () => _call(
                      () => ApiClient().post('/provider/jobs/${b['id']}/start', {'start_otp': _otpController.text.trim()}),
                      successMessage: 'Job started.',
                    )),
              ]),
              OutlinedButton.icon(
                onPressed: _acting ? null : () => _call(() => ApiClient().post('/provider/jobs/${b['id']}/notify-delay'), successMessage: 'Customer notified.'),
                icon: const Icon(Icons.schedule),
                label: const Text('Running late? Notify customer'),
              ),
              const SizedBox(height: 16),
            ],

            if (status == 'in_progress')
              _actionButton('Mark Completed', primaryColor, () => _call(() => ApiClient().post('/provider/jobs/${b['id']}/complete'), successMessage: 'Job marked complete.')),

            if (['assigned', 'in_progress', 'completed'].contains(status)) _buildChatSection(),
          ],
        ),
      ),
    );
  }

  Widget _buildChatSection() {
    return SectionCard(title: 'Messages', children: [
      if (_messages.isEmpty)
        const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Text('No messages yet. Say hello!', style: TextStyle(color: Colors.grey)))
      else
        ..._messages.map((m) {
          final mine = (m['sender_role'] as String?) == 'provider';
          return Align(
            alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
            child: Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              constraints: const BoxConstraints(maxWidth: 260),
              decoration: BoxDecoration(
                color: mine ? primaryColor : Colors.grey.shade200,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(m['message'] as String, style: TextStyle(color: mine ? Colors.white : Colors.black87)),
                  const SizedBox(height: 2),
                  Text(
                    '${mine ? 'You' : m['sender_name']}',
                    style: TextStyle(fontSize: 11, color: mine ? Colors.white70 : Colors.grey),
                  ),
                ],
              ),
            ),
          );
        }),
      const SizedBox(height: 8),
      Row(children: [
        Expanded(
          child: TextField(
            controller: _messageController,
            decoration: const InputDecoration(hintText: 'Type a message...', border: OutlineInputBorder(), isDense: true),
            onSubmitted: (_) => _sendMessage(),
          ),
        ),
        const SizedBox(width: 8),
        IconButton.filled(onPressed: _sendMessage, icon: const Icon(Icons.send)),
      ]),
    ]);
  }

  Widget _photoThumb(String path, String label) {
    return Expanded(
      child: Column(children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: AspectRatio(aspectRatio: 1, child: RemoteThumb(path: path, fallback: Container(color: Colors.grey.shade200))),
        ),
        const SizedBox(height: 4),
        Text(label, style: const TextStyle(fontSize: 12, color: Colors.grey)),
      ]),
    );
  }

  Widget _row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text.rich(TextSpan(children: [
        TextSpan(text: '$label: ', style: const TextStyle(fontWeight: FontWeight.w600)),
        TextSpan(text: value),
      ])),
    );
  }

  Widget _actionButton(String label, Color color, VoidCallback onPressed) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: FilledButton(
        onPressed: _acting ? null : onPressed,
        style: FilledButton.styleFrom(backgroundColor: color, padding: const EdgeInsets.symmetric(vertical: 14)),
        child: _acting
            ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
            : Text(label),
      ),
    );
  }
}
