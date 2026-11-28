#!/usr/bin/env raku
use v6.d;

# Example: Register and serve a slash command through the high-level client.
# Usage: DISCORD_BOT_TOKEN=... DISCORD_APP_ID=... raku examples/04-slash-commands.raku

use lib 'lib';
use Dusk::Client;
use Dusk::Interaction::Command;
use Dusk::Interaction::Response;
use Dusk::Rest::Endpoint;

my $token  = %*ENV<DISCORD_BOT_TOKEN> // die "Missing DISCORD_BOT_TOKEN";
my $app-id = %*ENV<DISCORD_APP_ID>    // die "Missing DISCORD_APP_ID";

my $client = Dusk::Client.new(token => $token);

# ==============================================================================
# 1. COMMAND REGISTRATION (Run only once or when the structure changes)
# ==============================================================================
sub register-command() {
    say "[*] Building the '/echo' Slash Command...";

    my $cmd = Dusk::Interaction::Command.new(
        name        => 'echo',
        description => 'Repeats what you say',
    ).add-option(
        name        => 'message',
        description => 'The text that the bot will repeat',
        type        => OPTION_STRING,
        required    => True,
    );

    my $route = Dusk::Rest::Endpoint.post-applications-commands(
        application-id => $app-id,
        body           => $cmd.to-hash,
    );

    say "[*] Sending payload to the Discord API...";
    my $res = await $client.rest.request($route);
    say "[+] Command registered successfully! (ID: $res<id>)";
}

# ==============================================================================
# 2. LISTENING AND RESPONDING (The Bot's Main Loop)
# ==============================================================================
sub start-bot() {
    say "[*] Connecting to the Discord Gateway...";

    await $client.connect;
    my $ready = await $client.await-ready;
    say "[+] Bot online as {$ready.user.username}";

    react {
        whenever $client.dispatcher.on-interaction-create -> $event {
            my $interaction = $event.interaction;

            # Ensure it is a Slash Command (type 2)
            if $interaction.type == 2 {
                my $cmd-name = $interaction.data.name;
                say "[Gateway] User used command: /$cmd-name";

                if $cmd-name eq 'echo' {
                    my $user-text = $interaction.data.options[0]<value>;

                    my $response = Dusk::Interaction::Response.reply(
                        "You said: **$user-text**"
                    );

                    my $route = Dusk::Rest::Endpoint.post-interactions-callback(
                        interaction-id    => $interaction.id,
                        interaction-token => $interaction.token,
                        body              => $response,
                    );

                    await $client.rest.request($route);
                    say "[+] Response sent!";
                }
            }
        }
    }
}

# Uncomment to register the command on your bot account
# await register-command();

start-bot();
