use Test;
use Dusk::Gateway::Heartbeat;

my $notified = Promise.new;
my $heartbeat = Dusk::Gateway::Heartbeat.new(
    interval      => 10,
    send-callback => -> $payload { },
    on-zombie     => -> { $notified.keep(True) }
);

$heartbeat.ack-received = False;
try { $heartbeat.start };
await Promise.anyof($notified, Promise.in(0.5));
$heartbeat.stop;

is $notified.status, Kept, 'a missed ACK calls on-zombie';

done-testing;
