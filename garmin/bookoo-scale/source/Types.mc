import Toybox.Lang;

module BookooScale {

    enum ScaleState {
        STATE_IDLE,         // not connected, nothing in progress
        STATE_REGISTERING,  // telling the watch which service we use
        STATE_SCANNING,     // looking for a scale
        STATE_CONNECTING,   // found one (or lost it) and waiting for the link
        STATE_SUBSCRIBING,  // linked, turning weight notifications on
        STATE_READY         // weight is arriving, commands are accepted
    }

    enum ScaleError {
        ERROR_NONE,
        ERROR_BLUETOOTH_UNAVAILABLE, // no BLE on this device, or it refused to start
        ERROR_SCAN_FAILED,           // the watch refused to scan
        ERROR_SCALE_NOT_FOUND,
        ERROR_CONNECT_FAILED,
        ERROR_CONNECT_TIMEOUT,
        ERROR_SERVICE_MISSING,       // linked, but it lacks the BOOKOO characteristics
        ERROR_SUBSCRIBE_FAILED,
        ERROR_DISCONNECTED,          // link lost, reconnecting
        ERROR_LINK_RESET             // a command got no answer, so we are reconnecting
    }

    enum ScaleCommand {
        COMMAND_TARE,
        COMMAND_START,
        COMMAND_STOP,
        COMMAND_RESET
    }

    enum CommandResult {
        RESULT_PENDING,        // sent; onCommandResult follows
        RESULT_OK,
        RESULT_NOT_CONNECTED,
        RESULT_BUSY,           // another command is still waiting for its answer
        RESULT_FAILED,
        RESULT_TIMED_OUT,
        RESULT_DISCONNECTED    // the link dropped before the answer came
    }

    //! Extend this and pass it to ScaleClient. The client only holds a weak
    //! reference, so keep your own reference to the listener.
    class ScaleListener {
        function initialize() {
        }

        //! error says why the state was entered, ERROR_NONE when all is well.
        function onStateChanged(state as ScaleState, error as ScaleError) as Void {
        }

        function onWeight(reading as WeightReading) as Void {
        }

        //! Called once for every command that returned RESULT_PENDING.
        function onCommandResult(command as ScaleCommand, result as CommandResult) as Void {
        }
    }
}
