use v6.d;

unit module Dusk::Voice::Dave;

constant OP-PREPARE-TRANSITION   = 21;
constant OP-EXECUTE-TRANSITION  = 22;
constant OP-TRANSITION-READY    = 23;
constant OP-PREPARE-EPOCH       = 24;
constant OP-MLS-EXTERNAL-SENDER = 25;
constant OP-MLS-KEY-PACKAGE     = 26;
constant OP-MLS-PROPOSALS       = 27;
constant OP-MLS-COMMIT-WELCOME  = 28;
constant OP-MLS-ANNOUNCE-COMMIT = 29;
constant OP-MLS-WELCOME         = 30;
constant OP-MLS-INVALID         = 31;
constant MAGIC-MARKER           = 0xFAFA;

my %BINARY-OPCODE = set 25, 26, 27, 28, 29, 30;

sub uleb-encode(Int $value --> Buf) {
    my $remaining = $value;
    my @bytes;
    repeat {
        my $byte = $remaining +& 0x7F;
        $remaining +>= 7;
        $byte +|= 0x80 if $remaining;
        @bytes.push($byte);
    } while $remaining;
    Buf.new(@bytes)
}

sub uleb-decode(Buf $buf, Int $offset is rw --> Int) {
    my $value = 0;
    my $shift = 0;
    loop {
        my $byte = $buf[$offset++];
        die 'truncated ULEB128 value' unless $byte.defined;
        $value +|= ($byte +& 0x7F) +< $shift;
        last unless $byte +& 0x80;
        $shift += 7;
    }
    $value
}

#| DAVE protocol frames carry the ciphertext first and the supplemental
#| fields after it, ending with the 0xFAFA magic marker.
class Frame {
    has Buf $.ciphertext is required;
    has Buf $.tag is required;
    has Int $.nonce is required;

    method encode(--> Buf) {
        my $nonce-bytes = uleb-encode($!nonce);
        my $supplemental = 8 + $nonce-bytes.elems + 1 + 2;
        Buf.new(
            |$!ciphertext.list,
            |$!tag.list,
            |$nonce-bytes.list,
            $supplemental,
            0xFA, 0xFA,
        )
    }

    method parse(Buf $raw --> Frame) {
        die 'DAVE frame is too short' if $raw.elems < 14;
        die 'DAVE magic marker mismatch'
            unless $raw[$raw.elems - 2] == 0xFA && $raw[$raw.elems - 1] == 0xFA;

        my $cursor = $raw.elems - 3;
        my $supplemental = $raw[$cursor--];
        die 'DAVE supplemental size mismatch' if $supplemental < 11 || $supplemental > $raw.elems;

        # Unencrypted ranges are empty for OPUS frames. The cursor now points
        # at the last byte of the ULEB128 nonce.
        my $nonce-end = $cursor;
        my $nonce-start = $cursor;
        while $nonce-start > 0 && ($raw[$nonce-start - 1] +& 0x80) {
            $nonce-start--;
        }
        my $decode-at = $nonce-start;
        my $nonce = uleb-decode($raw, $decode-at);

        my $tag-end = $nonce-start;
        my $tag-start = $tag-end - 8;
        die 'DAVE frame has no room for an auth tag' if $tag-start < 0;

        Frame.new(
            ciphertext => Buf.new($raw[0 ..^ $tag-start]),
            tag        => Buf.new($raw[$tag-start ..^ $tag-end]),
            nonce      => $nonce,
        )
    }
}

#| The cryptographic part of DAVE is provided by libdave through this role.
#| Tests inject a small provider; production uses the NativeCall provider.
role Provider {
    method supported(--> Bool) { False }
    method max-protocol-version(--> Int) { 0 }
    method reset() { }
    method set-external-sender(Buf $package) { }
    method key-package(Int $version --> Buf) { die 'no MLS provider' }
    method process-proposals(Buf $proposals) { }
    method process-commit(Buf $commit --> Bool) { False }
    method process-welcome(Buf $welcome --> Bool) { False }
    method encrypt(Buf $frame, Int $version, Int $epoch --> Buf) { die 'no MLS provider' }
    method decrypt(Buf $frame, Int $version, Int $epoch --> Buf) { die 'no MLS provider' }
}

class NullProvider does Provider { }

#| Tracks the DAVE negotiation state independently of the WebSocket transport.
class Session {
    has Provider $.provider = NullProvider.new;
    has Int $.protocol-version = 0;
    has Int $.epoch = 0;
    has Int $.transition-id = 0;
    has Bool $.ready = False;
    has Bool $.active = False;
    has @.events;

    method supported(--> Bool) { $!provider.supported }
    method max-protocol-version(--> Int) { $!provider.max-protocol-version }

    method identify-fields(--> Hash) {
        return {} unless self.supported;
        { max_dave_protocol_version => self.max-protocol-version }
    }

    method !record(Str $name, %fields) {
        @!events.push({ event => $name, |%fields });
    }

    method handle-op(Int $op, $payload --> Bool) {
        given $op {
            when OP-PREPARE-TRANSITION {
                $!transition-id = ($payload<transition_id> // 0).Int;
                $!ready = False;
                self!record('dave.prepare-transition', { version => 0 });
            }
            when OP-PREPARE-EPOCH {
                $!transition-id = ($payload<transition_id> // 0).Int;
                $!epoch = ($payload<epoch> // 0).Int;
                $!ready = False;
                self!record('dave.prepare-epoch', { epoch => $!epoch });
                $!provider.reset if $!epoch == 1;
            }
            when OP-MLS-EXTERNAL-SENDER {
                $!provider.set-external-sender($payload ~~ Buf ?? $payload !! Buf.new($payload.list));
                self!record('dave.external-sender', { });
            }
            when OP-MLS-PROPOSALS {
                $!provider.process-proposals($payload ~~ Buf ?? $payload !! Buf.new($payload.list));
                self!record('dave.proposals', { });
            }
            when OP-MLS-ANNOUNCE-COMMIT {
                my $ok = $!provider.process-commit($payload ~~ Buf ?? $payload !! Buf.new($payload.list));
                unless $ok {
                    self!record('dave.invalid-commit', { });
                    self.send-invalid();
                    return True;
                }
                $!ready = True;
                self!record('dave.commit', { epoch => $!epoch });
                self.send-ready();
                return True;
            }
            when OP-MLS-WELCOME {
                my $ok = $!provider.process-welcome($payload ~~ Buf ?? $payload !! Buf.new($payload.list));
                unless $ok {
                    self!record('dave.invalid-welcome', { });
                    self.send-invalid();
                    return True;
                }
                $!ready = True;
                self!record('dave.welcome', { epoch => $!epoch });
                self.send-ready();
                return True;
            }
            when OP-EXECUTE-TRANSITION {
                $!protocol-version = ($payload<version> // $payload<dave_protocol_version> // 0).Int;
                $!active = $!protocol-version > 0;
                $!ready = False;
                self!record('dave.execute', { version => $!protocol-version });
            }
            default { return False }
        }
        True
    }

    method send-ready(--> Buf) { encode-binary(OP-TRANSITION-READY, Buf.new) }
    method send-invalid(--> Buf) { encode-binary(OP-MLS-INVALID, Buf.new) }
    method send-key-package(--> Buf) {
        encode-binary(OP-MLS-KEY-PACKAGE, $!provider.key-package(self.max-protocol-version))
    }

    method is-binary(Int $op --> Bool) { %BINARY-OPCODE{$op}:exists }

    method encrypt-frame(Buf $frame --> Buf) {
        die 'DAVE is not active' unless $!active;
        my $cipher = $!provider.encrypt($frame, $!protocol-version, $!epoch);
        Frame.new(ciphertext => $cipher, tag => Buf.new(0 xx 8), nonce => 0).encode
    }

    method decrypt-frame(Buf $frame --> Buf) {
        die 'DAVE is not active' unless $!active;
        my $parsed = Frame.parse($frame);
        $!provider.decrypt($parsed.ciphertext, $!protocol-version, $!epoch)
    }
}

sub encode-binary(Int $op, Buf $payload, Int :$sequence --> Buf) is export {
    my @bytes;
    @bytes.push(($sequence +> 8) +& 0xFF, $sequence +& 0xFF) if $sequence.defined;
    @bytes.push($op);
    @bytes.append($payload.list);
    Buf.new(@bytes)
}

sub decode-binary(Buf $raw --> Hash) is export {
    die 'binary voice message is too short' if $raw.elems < 3;
    my $has-sequence = $raw[0] != 25 && $raw[0] != 26 && $raw[0] != 27
            && $raw[0] != 28 && $raw[0] != 29 && $raw[0] != 30 && $raw[0] != 31;
    my $offset = 0;
    my $sequence;
    if $has-sequence {
        $sequence = ($raw[0] +< 8) +| $raw[1];
        $offset = 2;
    }
    my $op = $raw[$offset++];
    { :$op, :$sequence, payload => Buf.new($raw[$offset ..^ $raw.elems]) }
}

sub export-constants() is export {
    {
        prepare-transition   => OP-PREPARE-TRANSITION,
        execute-transition   => OP-EXECUTE-TRANSITION,
        transition-ready     => OP-TRANSITION-READY,
        prepare-epoch        => OP-PREPARE-EPOCH,
        external-sender      => OP-MLS-EXTERNAL-SENDER,
        key-package          => OP-MLS-KEY-PACKAGE,
        proposals            => OP-MLS-PROPOSALS,
        commit-welcome       => OP-MLS-COMMIT-WELCOME,
        announce-commit      => OP-MLS-ANNOUNCE-COMMIT,
        welcome              => OP-MLS-WELCOME,
        invalid              => OP-MLS-INVALID,
    }
}
