=begin pod
=head1 Dusk::Gateway::Heartbeat

Manages periodic heartbeat cycle with the Discord Gateway.
Detects zombie connections when ACK is not received.

=end pod

unit class Dusk::Gateway::Heartbeat;

has Numeric $.interval is required;
has Bool    $.ack-received is rw = True;
has Int     $.sequence is rw = 0;
has         $!cancel-tap;
has         &.send-callback is required;  # Called to send heartbeat frame
has         &.on-zombie;                  # Called when an ACK is missed

method start() {
    $!ack-received = True;
    $!cancel-tap = Supply.interval($!interval / 1000).tap: {
        if $!ack-received {
            $!ack-received = False;
            &!send-callback(self!heartbeat-payload);
        } else {
            # Zombie connection detected. Notify the owner and stop this cycle;
            # the owner is responsible for opening a replacement socket.
            &!on-zombie() if &!on-zombie;
            self.stop();
        }
    }
}

method stop() {
    $!cancel-tap.close if $!cancel-tap;
    $!cancel-tap = Nil;
}

method ack() {
    $!ack-received = True;
}

method !heartbeat-payload(--> Str) {
    use JSON::Fast;
    to-json({ op => 1, d => $!sequence || Nil });
}
