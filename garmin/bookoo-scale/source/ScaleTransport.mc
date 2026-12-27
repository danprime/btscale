import Toybox.Lang;

module BookooScale {

    //! What ScaleClient needs from a radio. BleTransport is the real one; tests
    //! and the demo's mock build supply their own. Methods returning false have
    //! failed at once; true means the matching client callback will follow.
    class ScaleTransport {
        private var _client as WeakReference?;
        private var _failureDetail as String?;

        function initialize() {
        }

        //! Weak, because the client already holds the transport.
        function setClient(client as ScaleClient) as Void {
            _client = client.weak();
        }

        protected function client() as ScaleClient? {
            var ref = _client;
            if (ref == null || !ref.stillAlive()) {
                return null;
            }
            return ref.get() as ScaleClient?;
        }

        //! The last thing the radio complained about, for troubleshooting.
        function getFailureDetail() as String? {
            return _failureDetail;
        }

        protected function setFailureDetail(detail as String?) as Void {
            _failureDetail = detail;
        }

        //! Then client.onOpened().
        function open() as Boolean {
            return false;
        }

        //! Then client.onScaleFound(), at most once per scan.
        function startScan() as Boolean {
            return false;
        }

        //! Connect to the scale that was found. Then client.onLinkChanged().
        function connect() as Boolean {
            return false;
        }

        //! Turn weight notifications on. ERROR_NONE: client.onSubscribed() follows.
        function subscribe() as ScaleError {
            return ERROR_SUBSCRIBE_FAILED;
        }

        //! Then client.onWritten().
        function write(bytes as ByteArray) as Boolean {
            return false;
        }

        //! Stop scanning and drop the link. Safe to call in any state.
        function close() as Void {
        }
    }
}
