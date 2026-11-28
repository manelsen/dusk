use Dusk::Voice::Crypto;

#| Inbound voice receiver.
#|
#| Maps RTP SSRCs to Discord user IDs, decrypts each packet with the mode
#| negotiated at SELECT_PROTOCOL, runs the payload through an optional
#| decoder, and hands the result to a sink callback.
#|
#| Decoding note: Discord voice payloads are Opus. Raku has no in-core Opus
#| decoder, so the default decoder is an explicit pass-through (the `pcm`
#| key carries the Opus bytes and `decoded` is False). Inject a native
#| decoder through `decoder` to receive PCM. Keeping the hook explicit is
#| better than pretending the bytes are PCM.
unit class Dusk::Voice::Receiver;

#| 32-byte secret key from OP 4 SESSION_DESCRIPTION.
has Buf $.secret-key is required;

#| Encryption mode negotiated in SELECT_PROTOCOL.
has Str $.mode = 'aead_xchacha20_poly1305_rtpsize';

#| Optional payload decoder: (Buf $opus --> Buf). When omitted the Opus
#| payload is passed through unchanged and `decoded` is False.
has &.decoder;

#| Active DAVE session. When set and active, the transport-decrypted payload
#| is an E2EE frame and goes through DAVE before the optional decoder.
has $!dave-session;

method set-dave-session($session) { $!dave-session = $session }

#| Sink callback: called with a Hash per delivered frame.
has &!sink;

#| SSRC => Discord user ID.
has %!ssrc-user;

#| Optional user filter, populated from OP 15 MEDIA_SINK_WANTS.
has SetHash $!wanted-users .= new;

#| Register the SSRC announced by OP 5 SPEAKING for a given user.
method register-ssrc(Int $ssrc, Str $user-id) {
    %!ssrc-user{$ssrc} = $user-id;
}

#| Register a user directly (SSRC is assigned by the voice server).
method register-user(Str $user-id, Int $ssrc) {
    self.register-ssrc($ssrc, $user-id);
}

#| Return the user ID mapped to an SSRC, or Str if unknown.
method ssrc-user(Int $ssrc --> Str) {
    %!ssrc-user{$ssrc} // Str;
}

#| Drop mappings for a user that stopped speaking/left.
method unregister-user(Str $user-id) {
    for %!ssrc-user.keys -> $ssrc {
        %!ssrc-user{$ssrc}:delete if %!ssrc-user{$ssrc} eq $user-id;
    }
}

#| Set a per-frame sink callback.
method set-sink(&cb) { &!sink = &cb; }

#| Filter delivered frames to the given user IDs (from OP 15). An empty
#| list means "deliver every mapped user".
method set-wants(*@user-ids) {
    $!wanted-users = SetHash.new(@user-ids.map(*.Str));
}

#| Whether a user passes the current OP 15 filter.
method wanted(Str $user-id --> Bool) {
    $!wanted-users.elems == 0 || $!wanted-users{$user-id};
}

#| Decrypt and deliver one inbound RTP packet.
#| Returns the frame Hash, or Nil when the SSRC is unknown or filtered.
method handle-packet(Blob $packet --> Hash) {
    return Nil if $packet.elems < 12;

    my $header  = parse-rtp-header($packet);
    my $ssrc    = $header<ssrc>;
    my $user-id = self.ssrc-user($ssrc);
    return Nil unless $user-id.defined && $user-id ne '';
    return Nil unless self.wanted($user-id);

    my $opus = decrypt-frame($packet, $!secret-key, mode => $!mode);
    $opus = $!dave-session.decrypt-frame($opus)
        if $!dave-session && $!dave-session.active;
    my $pcm  = &!decoder.defined ?? &!decoder($opus) !! $opus;

    my %frame =
        user-id   => $user-id,
        ssrc      => $ssrc,
        sequence  => $header<sequence>,
        timestamp => $header<timestamp>,
        opus      => $opus,
        pcm       => $pcm,
        decoded   => &!decoder.defined,
    ;

    &!sink(%frame) if &!sink.defined;
    %frame;
}

#| Convenience wrapper: decrypt without delivering to the sink.
method decode-packet(Blob $packet --> Buf) {
    decrypt-frame($packet, $!secret-key, mode => $!mode);
}
