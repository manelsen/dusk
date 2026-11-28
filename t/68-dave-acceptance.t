use v6.d;
use Test;
use JSON::Fast;

# E7 — live DAVE acceptance.
#
# This test is intentionally inert in normal runs. It only starts the live
# harness when the operator exports the test channel and token explicitly.
# It never reads .env, never falls back to DISCORD_BOT_TOKEN, and never uses
# the network otherwise.

my $channel = (%*ENV<DUSK_TEST_VOICE_CHANNEL> // '').trim;
my $token   = (%*ENV<DUSK_TEST_VOICE_TOKEN>   // '').trim;

unless $channel.chars && $token.chars {
    skip 'DUSK_TEST_VOICE_CHANNEL and DUSK_TEST_VOICE_TOKEN are not set; live DAVE acceptance not run', 1;
    done-testing;
    exit;
}

subtest 'live voice acceptance harness' => {
    my $root = $?FILE.IO.parent.parent.absolute;
    my $proc = run $*EXECUTABLE,
        "-I{$root}/lib",
        "{$root}/tools/voice-acceptance.raku",
        :out, :err, :cwd($root);
    my $out-promise = start $proc.out.slurp;
    my $err-promise = start $proc.err.slurp;
    my $stdout = await $out-promise;
    my $stderr = await $err-promise;
    my $exit   = $proc.exitcode;

    is $exit, 0, 'voice-acceptance exits successfully'
        or diag "stderr:\n$stderr\nstdout:\n$stdout";

    my %report = try from-json($stdout) // {};
    isnt %report.elems, 0, 'voice-acceptance emitted a JSON report';

    ok %report<dave-supported>, 'the harness negotiated DAVE support';
    ok %report<dave-active>, 'DAVE is active for the session';
    ok %report<speaking-sent>, 'OP 5 SPEAKING was sent before media';
    nok %report<dave-downgraded>, 'the DAVE protocol did not downgrade';

    my %frame = %report<decoded-frame> // {};
    ok %frame<from-other-client>, 'a frame from the other client was decoded';
    ok %frame<dave-active>, 'the peer frame was decrypted inside an active DAVE session';
    ok (%frame<bytes> // 0) > 0, 'the decoded frame carried a non-empty payload';
};

done-testing;
