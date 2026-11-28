use Dusk::Voice::Gateway;
use Dusk::Voice::UDP;
use Dusk::Voice::Audio;
use Dusk::Voice::Crypto;
use Dusk::Voice::Receiver;
use Dusk::Error;
use Dusk::Observability;

#| Voice session facade.
#|
#| DAVE (voice E2EE, MLS, opcodes 21–31) is intentionally NOT implemented
#| in this epic. Discord is migrating calls to E2EE and recommends DAVE
#| support, so this is a tracked follow-up rather than a silent omission:
#| see dave-follow-up() and the PRD non-goals.
unit class Dusk::Voice::Client;

#| Guild ID for this voice session.
has Str $.guild-id   is required;

#| Voice channel ID to connect to.
has Str $.channel-id is required;

#| User ID of the bot.
has Int $.user-id    is required;

#| Set from VOICE_STATE_UPDATE before calling connect().
has Str $.session-id is rw = '';

#| Set from VOICE_SERVER_UPDATE before calling connect().
has Str $.token      is rw = '';

#| Set from VOICE_SERVER_UPDATE before calling connect().
has Str $.endpoint   is rw = '';

has Bool $!connected = False;
has $!gw;
has $!udp;
has $!receiver;
has $!stop-audio = False;
has &!frame-source;

#| Whether the bot is currently connected to a voice channel.
method is-connected(--> Bool) { $!connected }

#| Inbound receiver, available once connect() has completed.
method receiver(--> Dusk::Voice::Receiver) { $!receiver }

#| DAVE is not implemented yet. Callers can check this instead of
#| discovering it from a failed handshake.
method dave-supported(--> Bool) { self.defined && $!gw ?? $!gw.dave-supported !! False }
method dave-session() { $!gw ?? $!gw.dave-session !! Nil }

#| Reason and scope for the DAVE follow-up.
method dave-follow-up(--> Str) {
    'DAVE (E2EE voice, MLS key exchange, opcodes 21-31, AES-128-GCM frames '
    ~ 'with 0xFAFA marker) is not implemented. Requires an MLS/libdave '
    ~ 'dependency; tracked as a follow-up in the bot-ready PRD.';
}

#| Test seam: replace the voice gateway.
method set-gateway($gw) { $!gw = $gw }

#| Test seam: replace the UDP transport.
method set-udp($udp) { $!udp = $udp }

#| Test seam: mark the session as connected without a real handshake.
method set-connected(Bool $value = True) { $!connected = $value }

#| Test seam: replace the Opus frame source used by play().
#| The callback must return a Supply of Buf packets.
method set-frame-source(&cb) { &!frame-source = &cb }

#| Establish full Voice connection: WebSocket handshake + UDP IP Discovery.
#| Requires session-id, token, and endpoint to be set beforehand.
method connect(--> Promise) {
    start {
        $!gw = Dusk::Voice::Gateway.new(
            endpoint   => $!endpoint,
            token      => $!token,
            session-id => $!session-id,
            guild-id   => $!guild-id.Int,
            user-id    => $!user-id,
        );

        await $!gw.connect();

        # UDP IP Discovery
        $!udp = Dusk::Voice::UDP.new(
            server-ip   => $!gw.server-ip,
            server-port => $!gw.server-port,
            ssrc        => $!gw.ssrc,
        );

        my $discovery = await $!udp.discover();

        # Tell Discord our public IP/port with the mode negotiated in READY
        $!gw.send-select-protocol(ip => $discovery<ip>, port => $discovery<port>);

        # Wait for SESSION_DESCRIPTION (OP 4) — secret key arrives here
        await Promise.anyof($!gw.session-ready, Promise.in(10));
        die Dusk::Error::VoiceSessionTimeout.new() if $!gw.secret-key.elems != 32;

        $!receiver = Dusk::Voice::Receiver.new(
            secret-key => $!gw.secret-key,
            mode       => $!gw.encryption-mode,
        );
        $!receiver.set-dave-session($!gw.dave-session);
        # Map SSRCs from inbound OP 5 SPEAKING notifications.
        $!gw.set-speaking-handler(-> $user-id, $ssrc {
            $!receiver.register-ssrc($ssrc, $user-id);
        });
        $!udp.start-receiving(-> $packet { $!receiver.handle-packet($packet) });

        $!connected = True;
        voice-state-change(
            from      => 'connecting',
            to        => 'connected',
            guild-id  => $!guild-id.Str,
            channel-id => $!channel-id.Str,
            user-id   => $!user-id.Str,
        );
    }
}

#| Play audio from $source (file path). Blocks until audio ends or stop()
#| is called. Sends OP 5 SPEAKING=1 before the first RTP frame and OP 5
#| SPEAKING=0 when playback ends, as the voice protocol requires.
method play(Str $source? --> Promise) {
    start {
        die "Not connected to voice" unless $!connected;
        $!stop-audio = False;

        my $frames = &!frame-source.defined
            ?? &!frame-source()
            !! Dusk::Voice::Audio.new(
                   source => ($source // die "play() needs an audio source or a frame source"),
               ).frames();

        my $seq   = 0;
        my $ts    = 0;
        my $nonce = 0;

        $!gw.send-speaking(speaking => 1, ssrc => $!gw.ssrc)
            if $!gw;

        LEAVE {
            $!gw.send-speaking(speaking => 0, ssrc => $!gw.ssrc)
                if $!gw;
        }

        react {
            whenever $frames -> $pcm-frame {
                last if $!stop-audio;

                my $media = Buf.new($pcm-frame.list);
                $media = $!gw.dave-session.encrypt-frame($media)
                    if $!gw.dave-session.active;

                my $packet = $!gw.encryption-mode eq 'aead_xchacha20_poly1305_rtpsize'
                    ?? encrypt-frame-xchacha(
                           $media,
                           Buf.new($!gw.secret-key.list),
                           ssrc          => $!gw.ssrc,
                           sequence      => ++$seq,
                           timestamp     => ($ts += 960),
                           nonce-counter => ++$nonce,
                       )
                    !! encrypt-frame(
                           $media,
                           Buf.new($!gw.secret-key.list),
                           ssrc          => $!gw.ssrc,
                           sequence      => ++$seq,
                           timestamp     => ($ts += 960),
                       );
                $!udp.send-frame(Buf.new($packet.list));

                # Pace UDP frames at 20ms intervals
                sleep 0.020;
            }
        }
    }
}

#| Send OP 15 MEDIA_SINK_WANTS through the voice gateway and filter inbound
#| frames to the requested users.
method set-media-sink-wants(
    :@want, :$any, :@ssrc,
    :$max-bitrate, :$max-framerate, :$max-framesize,
    :$max-height, :$max-width,
) {
    $!gw.send-media-sink-wants(
        :@want, :$any, :@ssrc,
        :$max-bitrate, :$max-framerate, :$max-framesize,
        :$max-height, :$max-width,
    ) if $!gw;
    $!receiver.set-wants(|@want) if $!receiver;
}

#| Stop audio playback immediately.
method stop() {
    $!stop-audio = True;
}

#| Disconnect from voice, close WebSocket and UDP socket.
method disconnect() {
    $!stop-audio = True;
    $!udp.stop-receiving() if $!udp;
    $!gw.disconnect()      if $!gw;
    $!udp.close()          if $!udp;
    $!connected = False;
    voice-state-change(from => 'connected', to => 'disconnected', guild-id => $!guild-id.Str);
}
