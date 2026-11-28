use Test;
use JSON::Fast;
use Dusk::Voice::Dave;
use Dusk::Voice::Gateway;

class FakeProvider does Dusk::Voice::Dave::Provider {
    has Buf $.external;

    method supported(--> Bool) { True }
    method max-protocol-version(--> Int) { 1 }
    method set-external-sender(Buf $package) { $!external = $package }
    method process-proposals(Buf $proposals) { }
    method process-commit(Buf $commit --> Bool) { True }
    method process-welcome(Buf $welcome --> Bool) { True }
    method key-package(Int $version --> Buf) { Buf.new(1, 2, 3) }
    method encrypt(Buf $frame, Int $version, Int $epoch --> Buf) {
        Buf.new($frame.list.map({ $_ +^ 0xAA }))
    }
    method decrypt(Buf $frame, Int $version, Int $epoch --> Buf) {
        Buf.new($frame.list.map({ $_ +^ 0xAA }))
    }
}

my $frame = Dusk::Voice::Dave::Frame.new(
    ciphertext => Buf.new(1, 2, 3, 4),
    tag        => Buf.new(1, 2, 3, 4, 5, 6, 7, 8),
    nonce      => 300,
);
my $encoded = $frame.encode;
is-deeply $encoded[$encoded.elems - 2 ..^ $encoded.elems].list, (0xFA, 0xFA),
    'a DAVE frame ends with the magic marker';
my $parsed = Dusk::Voice::Dave::Frame.parse($encoded);
is $parsed.nonce, 300, 'the ULEB128 nonce survives a round trip';
is-deeply $parsed.ciphertext.list, (1, 2, 3, 4), 'ciphertext survives a round trip';
is-deeply $parsed.tag.list, (1, 2, 3, 4, 5, 6, 7, 8), 'the eight-byte tag survives a round trip';

my $provider = FakeProvider.new;
my $session = Dusk::Voice::Dave::Session.new(provider => $provider);
is-deeply $session.identify-fields, { max_dave_protocol_version => 1 },
    'Identify advertises the supported DAVE version';
ok $session.handle-op(24, { transition_id => 7, epoch => 1 }), 'prepare epoch is handled';
ok $session.handle-op(25, Buf.new(9, 8, 7)), 'external sender package is handled';
ok $session.handle-op(30, Buf.new(4, 5, 6)), 'welcome is handled';
is $session.epoch, 1, 'the session tracks the MLS epoch';
ok $session.ready, 'the session is ready after a successful welcome';
is-deeply $session.send-key-package.list, (26, 1, 2, 3),
    'the key package is sent with the documented opcode';

ok $session.handle-op(22, { version => 1 }), 'execute transition is handled';
ok $session.active, 'DAVE becomes active after execution';

my $plaintext = Buf.new(10, 20, 30);
my $protected = $session.encrypt-frame($plaintext);
is-deeply $session.decrypt-frame($protected), $plaintext,
    'a DAVE frame decrypts back to the original frame';

my $binary = decode-binary(Buf.new(0, 5, 30, 1, 2));
is $binary<op>, 30, 'a server binary message carries its opcode';
is $binary<sequence>, 5, 'a server binary message carries its sequence number';

my $no-sequence = decode-binary(Buf.new(26, 1, 2, 3));
is $no-sequence<op>, 26, 'a client binary message has no sequence number';
is $no-sequence<sequence>, Any, 'client messages leave the sequence undefined';

my @sent;
my $gateway = Dusk::Voice::Gateway.new(
    endpoint          => 'voice.example.test',
    token             => 'test-token',
    session-id        => 'session',
    guild-id          => 123,
    user-id           => 456,
    heartbeat-interval => 1000,
);
$gateway.set-mock-sender(-> $payload { @sent.push($payload) });
$gateway.set-dave-provider(FakeProvider.new);
await $gateway.connect;
ok $gateway.dave-supported, 'the voice gateway advertises DAVE support';
my $identify = from-json(@sent[0]);
is $identify<d><max_dave_protocol_version>, 1,
    'Identify carries the highest supported DAVE version';

ok $gateway.inject-dave-op(24, { transition_id => 1, epoch => 1 }),
    'the gateway accepts a prepare-epoch opcode';
is @sent[1][0], 26, 'the gateway replies with a key package opcode';
ok $gateway.inject-dave-op(30, Buf.new(1, 2, 3)), 'the gateway accepts a welcome';
is @sent[2][0], 23, 'the gateway signals transition ready after a welcome';
ok $gateway.inject-dave-op(22, { version => 1 }), 'the gateway accepts execute transition';
ok $gateway.dave-session.active, 'DAVE is active on the voice gateway';

done-testing;
