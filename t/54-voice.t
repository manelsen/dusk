use v6;
use Test;
use JSON::Fast;

use Dusk::Voice::Gateway;
use Dusk::Voice::Client;
use Dusk::Voice::Receiver;
use Dusk::Voice::UDP;
use Dusk::Voice::Crypto;

# E5 — Voice protocol basics.
# Covers: OP 5 SPEAKING around playback, encryption-mode negotiation from
# OP 2 READY, inbound RTP decrypt + sink callback keyed by SSRC, OP 15
# media sink wants, and the documented DAVE follow-up.

my $libsodium-available = do {
    try { run('ldconfig', '-p', :out).out.slurp ~~ /libsodium/; True } // False
};

plan 7;

subtest 'OP 5 SPEAKING payload carries speaking flag and ssrc', {
    my @sent;
    my $gw = Dusk::Voice::Gateway.new(
        endpoint   => 'wss://mock.discord.media/?v=4',
        token      => 'voice_token',
        session-id => 'sess',
        guild-id   => 1,
        user-id    => 42,
    );
    $gw.set-mock-sender(-> $p { @sent.push(from-json($p)) });

    $gw.send-speaking(speaking => 1, ssrc => 777);
    $gw.send-speaking(speaking => 0, ssrc => 777);

    is @sent.elems, 2, 'Two speaking payloads sent';
    is @sent[0]<op>, 5, 'First payload is OP 5';
    is @sent[0]<d><speaking>, 1, 'First payload starts speaking';
    is @sent[0]<d><ssrc>, 777, 'First payload carries the SSRC';
    is @sent[1]<op>, 5, 'Second payload is OP 5';
    is @sent[1]<d><speaking>, 0, 'Second payload stops speaking';

    my @mapped;
    $gw.set-speaking-handler(-> $uid, $ssrc { @mapped.push([$uid, $ssrc]) });
    $gw.inject-op({ op => 5, d => { user_id => '99', ssrc => 1234, speaking => 1 } });
    is @mapped.elems, 1, 'Inbound OP 5 reaches the speaking handler';
    is-deeply @mapped[0], ['99', 1234], 'Inbound OP 5 maps SSRC to user';
};

subtest 'play() brackets playback with OP 5 SPEAKING', {
    unless $libsodium-available {
        skip 'libsodium not found', 5;
        return;
    }

    my @events;
    my @frames;

    my $gw = Dusk::Voice::Gateway.new(
        endpoint   => 'wss://mock.discord.media/?v=4',
        token      => 'voice_token',
        session-id => 'sess',
        guild-id   => 1,
        user-id    => 42,
    );
    $gw.ssrc = 777;
    $gw.secret-key = Buf.new((1..32).list);
    $gw.set-mock-sender(-> $p {
        my $d = from-json($p);
        @events.push($d<op> == 5 ?? "speak-{$d<d><speaking>}" !! "op-{$d<op>}");
    });

    my $udp = Dusk::Voice::UDP.new(
        server-ip   => '127.0.0.1',
        server-port => 50000,
        ssrc        => 777,
    );
    $udp.set-mock-socket(-> $b { @events.push('frame'); @frames.push($b) });

    my $client = Dusk::Voice::Client.new(
        guild-id   => '1',
        channel-id => '2',
        user-id    => 42,
    );
    $client.set-gateway($gw);
    $client.set-udp($udp);
    $client.set-connected(True);
    $client.set-frame-source(-> {
        supply {
            emit Buf.new(0xAA xx 20);
            emit Buf.new(0xBB xx 20);
        }
    });

    await $client.play();

    is @events[0], 'speak-1', 'SPEAKING 1 is the first event';
    is @events[*-1], 'speak-0', 'SPEAKING 0 is the last event';
    is @events.grep(* eq 'frame').elems, 2, 'Two RTP frames sent between them';
    is @events[0], @events.first, 'No frame precedes SPEAKING 1';
    is $gw.encryption-mode, 'aead_xchacha20_poly1305_rtpsize',
        'Playback uses the negotiated AEAD mode';
};

subtest 'encryption mode is negotiated from OP 2 READY modes', {
    my $gw = Dusk::Voice::Gateway.new(
        endpoint   => 'wss://mock.discord.media/?v=4',
        token      => 'voice_token',
        session-id => 'sess',
        guild-id   => 1,
        user-id    => 1,
    );
    my @sent;
    $gw.set-mock-sender(-> $p { @sent.push(from-json($p)) });

    $gw.inject-op({
        op => 2,
        d  => {
            ssrc  => 1234,
            ip    => '192.0.2.10',
            port  => 50001,
            modes => ['xsalsa20_poly1305', 'aead_xchacha20_poly1305_rtpsize'],
        },
    });

    is $gw.negotiate-mode, 'aead_xchacha20_poly1305_rtpsize',
        'aead_xchacha20_poly1305_rtpsize preferred when offered';
    is $gw.encryption-mode, 'aead_xchacha20_poly1305_rtpsize',
        'Negotiated mode exposed on the gateway';

    $gw.send-select-protocol(ip => '203.0.113.5', port => 54321);
    my $op1 = @sent.first({ .<op> == 1 });
    is $op1<d><data><mode>, 'aead_xchacha20_poly1305_rtpsize',
        'SELECT_PROTOCOL sends the negotiated mode';

    my $legacy = Dusk::Voice::Gateway.new(
        endpoint   => 'wss://mock.discord.media/?v=4',
        token      => 'voice_token',
        session-id => 'sess',
        guild-id   => 1,
        user-id    => 1,
    );
    $legacy.inject-op({
        op => 2,
        d  => { ssrc => 1, ip => '192.0.2.10', port => 1, modes => ['xsalsa20_poly1305'] },
    });
    is $legacy.negotiate-mode, 'xsalsa20_poly1305',
        'Falls back to xsalsa when it is the only offered mode';
};

subtest 'OP 15 media sink wants payload', {
    my @sent;
    my $gw = Dusk::Voice::Gateway.new(
        endpoint   => 'wss://mock.discord.media/?v=4',
        token      => 'voice_token',
        session-id => 'sess',
        guild-id   => 1,
        user-id    => 1,
    );
    $gw.set-mock-sender(-> $p { @sent.push(from-json($p)) });

    $gw.send-media-sink-wants(want => ['111', '222'], ssrc => [333], max-bitrate => 64000);

    my $op15 = @sent.first({ .<op> == 15 });
    ok $op15.defined, 'OP 15 was sent';
    is-deeply $op15<d><want>, ['111', '222'], 'want user list is preserved';
    is-deeply $op15<d><ssrc>, [333], 'ssrc filter is preserved';
    is $op15<d><max_bitrate>, 64000, 'max_bitrate is forwarded';
};

subtest 'inbound RTP is mapped by SSRC, decrypted, and delivered to the sink', {
    unless $libsodium-available {
        skip 'libsodium not found', 6;
        return;
    }

    my $key = Buf.new((1..32).list);
    my $opus = Buf.new(0xAB xx 30);
    my $packet = encrypt-frame-xchacha(
        $opus, $key,
        ssrc => 4242, sequence => 7, timestamp => 960, nonce-counter => 5,
    );

    my @frames;
    my $receiver = Dusk::Voice::Receiver.new(
        secret-key => $key,
        mode       => 'aead_xchacha20_poly1305_rtpsize',
        decoder    => -> $b { Buf.new(0x42 xx 4) },
    );
    $receiver.register-ssrc(4242, 'user-4242');
    $receiver.set-sink(-> $f { @frames.push($f) });

    my $frame = $receiver.handle-packet($packet);

    ok $frame.defined, 'handle-packet returned a frame';
    is $frame<user-id>, 'user-4242', 'SSRC mapped to the speaking user';
    is $frame<ssrc>, 4242, 'SSRC exposed on the frame';
    is $frame<sequence>, 7, 'RTP sequence exposed';
    is $frame<timestamp>, 960, 'RTP timestamp exposed';
    is-deeply $frame<opus>, $opus, 'Opus payload decrypted';
    is $frame<pcm>.elems, 4, 'Decoder output exposed as pcm';
    is @frames.elems, 1, 'Sink callback invoked once';
    is @frames[0]<user-id>, 'user-4242', 'Sink received the mapped frame';
};

subtest 'unknown SSRC is dropped without touching the sink', {
    unless $libsodium-available {
        skip 'libsodium not found', 3;
        return;
    }

    my $key = Buf.new((1..32).list);
    my $packet = encrypt-frame-xchacha(
        Buf.new(0xCD xx 10), $key,
        ssrc => 9999, sequence => 1, timestamp => 20, nonce-counter => 1,
    );

    my @frames;
    my $receiver = Dusk::Voice::Receiver.new(
        secret-key => $key,
        mode       => 'aead_xchacha20_poly1305_rtpsize',
    );
    $receiver.set-sink(-> $f { @frames.push($f) });

    my $frame = $receiver.handle-packet($packet);
    nok $frame.defined, 'Unknown SSRC returns no frame';
    is @frames.elems, 0, 'Sink was not called';
    is $receiver.ssrc-user(9999), Str, 'No user mapped for the unknown SSRC';
};

subtest 'DAVE is a documented follow-up, not a silent omission', {
    nok Dusk::Voice::Client.dave-supported, 'DAVE is not reported as supported';
    ok Dusk::Voice::Client.dave-follow-up.contains('DAVE'),
        'The follow-up reason names DAVE';
    ok Dusk::Voice::Client.dave-follow-up.contains('MLS'),
        'The follow-up reason names the MLS dependency';
};
