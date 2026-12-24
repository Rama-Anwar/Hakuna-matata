import 'dart:js_interop';

@JS('masarDemo')
external JSString _masarDemo(JSString id, JSString input);
String runDemo(String id, String data) => _masarDemo(id.toJS, data.toJS).toDart;
