use v6.d;
use NativeCall;
use Dusk::Voice::Dave;

unit class Dusk::Voice::Dave::NativeProvider does Dusk::Voice::Dave::Provider;

constant LIB-DAVE = %*ENV<DUSK_DAVE_LIB> // 'ext/libdave/libdave.so';

sub daveMaxSupportedProtocolVersion() returns uint16 is native(LIB-DAVE) { * }
sub daveSessionCreate(Pointer, Str, Pointer, Pointer) returns Pointer is native(LIB-DAVE) { * }
sub daveSessionDestroy(Pointer) is native(LIB-DAVE) { * }
sub daveSessionInit(Pointer, uint16, uint64, Str) is native(LIB-DAVE) { * }
sub daveSessionReset(Pointer) is native(LIB-DAVE) { * }
sub daveSessionSetExternalSender(Pointer, CArray[uint8], size_t) is native(LIB-DAVE) { * }
sub daveSessionProcessProposals(Pointer, CArray[uint8], size_t, CArray[Pointer], CArray[size_t]) is native(LIB-DAVE) { * }
sub daveSessionProcessCommit(Pointer, CArray[uint8], size_t) returns Pointer is native(LIB-DAVE) { * }
sub daveSessionProcessWelcome(Pointer, CArray[uint8], size_t) returns Pointer is native(LIB-DAVE) { * }
sub daveSessionGetMarshalledKeyPackage(Pointer, CArray[Pointer], CArray[size_t]) is native(LIB-DAVE) { * }
sub daveSessionGetKeyRatchet(Pointer, Str) returns Pointer is native(LIB-DAVE) { * }
sub daveCommitResultIsFailed(Pointer) returns Bool is native(LIB-DAVE) { * }
sub daveCommitResultDestroy(Pointer) is native(LIB-DAVE) { * }
sub daveWelcomeResultDestroy(Pointer) is native(LIB-DAVE) { * }
sub daveFree(Pointer) is native(LIB-DAVE) { * }
sub daveKeyRatchetDestroy(Pointer) is native(LIB-DAVE) { * }
sub daveEncryptorCreate() returns Pointer is native(LIB-DAVE) { * }
sub daveEncryptorDestroy(Pointer) is native(LIB-DAVE) { * }
sub daveEncryptorSetKeyRatchet(Pointer, Pointer) is native(LIB-DAVE) { * }
sub daveEncryptorAssignSsrcToCodec(Pointer, uint32, int32) is native(LIB-DAVE) { * }
sub daveEncryptorEncrypt(Pointer, int32, uint32, CArray[uint8], size_t,
                         CArray[uint8], size_t, CArray[size_t]) returns int32 is native(LIB-DAVE) { * }
sub daveEncryptorGetMaxCiphertextByteSize(Pointer, int32, size_t) returns size_t is native(LIB-DAVE) { * }
sub daveDecryptorCreate() returns Pointer is native(LIB-DAVE) { * }
sub daveDecryptorDestroy(Pointer) is native(LIB-DAVE) { * }
sub daveDecryptorTransitionToKeyRatchet(Pointer, Pointer) is native(LIB-DAVE) { * }
sub daveDecryptorDecrypt(Pointer, int32, CArray[uint8], size_t,
                         CArray[uint8], size_t, CArray[size_t]) returns int32 is native(LIB-DAVE) { * }
sub daveDecryptorGetMaxPlaintextByteSize(Pointer, int32, size_t) returns size_t is native(LIB-DAVE) { * }


has Str $.user-id is required;
has UInt $.group-id = 0;
has Pointer $!session;
has Pointer $!ratchet;
has Pointer $!encryptor;
has Pointer $!decryptor;
has Bool $!ready = False;

submethod TWEAK() {
    $!session = daveSessionCreate(Pointer, $!user-id, Pointer, Pointer);
    die 'libdave could not create a session' unless $!session;
    daveSessionInit($!session, self.max-protocol-version, $!group-id, $!user-id);
}

submethod DESTROY() {
    daveEncryptorDestroy($!encryptor) if $!encryptor;
    daveDecryptorDestroy($!decryptor) if $!decryptor;
    daveKeyRatchetDestroy($!ratchet) if $!ratchet;
    daveSessionDestroy($!session) if $!session;
}

method supported(--> Bool) { True }
method max-protocol-version(--> Int) { daveMaxSupportedProtocolVersion() }

method reset() {
    daveSessionReset($!session) if $!session;
    $!ready = False;
}

method set-external-sender(Buf $package) {
    my $bytes = CArray[uint8].new($package.list);
    daveSessionSetExternalSender($!session, $bytes, $package.elems);
}

method process-proposals(Buf $proposals) {
    my $bytes = CArray[uint8].new($proposals.list);
    my $out = CArray[Pointer].new;
    my $length = CArray[size_t].new;
    daveSessionProcessProposals($!session, $bytes, $proposals.elems, $out, $length);
    daveFree($out[0]) if $out[0];
}

method process-commit(Buf $commit --> Bool) {
    my $bytes = CArray[uint8].new($commit.list);
    my $result = daveSessionProcessCommit($!session, $bytes, $commit.elems);
    return False unless $result;
    my $failed = daveCommitResultIsFailed($result);
    daveCommitResultDestroy($result);
    $!ready = !$failed;
    !$failed
}

method process-welcome(Buf $welcome --> Bool) {
    my $bytes = CArray[uint8].new($welcome.list);
    my $result = daveSessionProcessWelcome($!session, $bytes, $welcome.elems);
    return False unless $result;
    daveWelcomeResultDestroy($result);
    $!ready = True;
    True
}

method key-package(Int $version --> Buf) {
    my $out = CArray[Pointer].new;
    $out[0] = Pointer;
    my $length = CArray[size_t].new(0);
    daveSessionGetMarshalledKeyPackage($!session, $out, $length);
    die 'libdave did not produce a key package' unless $out[0];
    my $size = $length[0];
    my $bytes-for-pointer = nativecast(CArray[uint8], $out[0]);
    my $bytes = Buf.new((^$size).map({ $bytes-for-pointer[$_] }));
    daveFree($out[0]);
    $bytes
}

method !ensure-ratchet() {
    return if $!ratchet;
    $!ratchet = daveSessionGetKeyRatchet($!session, $!user-id);
    die 'libdave has no key ratchet for this user' unless $!ratchet;
    $!encryptor //= daveEncryptorCreate();
    $!decryptor //= daveDecryptorCreate();
    daveEncryptorSetKeyRatchet($!encryptor, $!ratchet);
    daveEncryptorAssignSsrcToCodec($!encryptor, 0, 1); # OPUS
    daveDecryptorTransitionToKeyRatchet($!decryptor, $!ratchet);
}

method encrypt(Buf $frame, Int $version, Int $epoch --> Buf) {
    self!ensure-ratchet;
    my $capacity = daveEncryptorGetMaxCiphertextByteSize($!encryptor, 0, $frame.elems);
    my $input = CArray[uint8].new($frame.list);
    my $output = CArray[uint8].new;
    my $written = CArray[size_t].new;
    my $code = daveEncryptorEncrypt($!encryptor, 0, 0, $input, $frame.elems,
                                    $output, $capacity, $written);
    die "libdave encryption failed with code $code" unless $code == 0;
    Buf.new((^$written[0]).map({ $output[$_] }))
}

method decrypt(Buf $frame, Int $version, Int $epoch --> Buf) {
    self!ensure-ratchet;
    my $capacity = daveDecryptorGetMaxPlaintextByteSize($!decryptor, 0, $frame.elems);
    my $input = CArray[uint8].new($frame.list);
    my $output = CArray[uint8].new;
    my $written = CArray[size_t].new;
    my $code = daveDecryptorDecrypt($!decryptor, 0, $input, $frame.elems,
                                    $output, $capacity, $written);
    die "libdave decryption failed with code $code" unless $code == 0;
    Buf.new((^$written[0]).map({ $output[$_] }))
}
