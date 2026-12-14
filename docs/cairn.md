# I put my coding agents on my Garmin

At 10:44 the night before a ski trip to Cervinia, I made the mistake of telling the group chat I was still prompting.

Two minutes later a friend suggested I should do it from my Garmin.

I had a choice. Get eight hours of sleep for once, or figure out where the letter Q goes on a circle.

![Cairn Ski on the Garmin simulator showing two threads running and zero waiting](images/ski.png)

## The most expensive pocket in my jacket

I already have T3 Code on my phone. If an agent wants to change how we bill a customer, I want the whole diff on that screen.

Getting to that screen on a chairlift involves taking off a glove, finding a zipper with the other glove and briefly considering how well Find My works in powder.

Sometimes the payoff is watching a test suite run.

I wanted to know whether it was worth opening the pocket.

So I built **Cairn**, a free Garmin watch app for T3 Code. It tells me how many coding threads are running and how many need an answer. You can open it without starting an activity.

Maybe you just racked the bar at the gym. Maybe you’re back on the ground at the climbing wall with chalk on your hands. Maybe you’ve finished a paddle and your phone is three rolls deep in a dry bag. Is it worth getting it out?

For ski days, I made a separate data field called **Cairn Ski**. Speed, vertical drop, coding agents. Absolutely normal stuff to have on a watch.

## Three rides up

Here's a bug I'd happily race down the mountain. Some new customers get two welcome emails.

Over coffee I ask an agent to reproduce it. Have the email provider accept a message, drop the response, then see what the worker does on retry. I pick **Follow 8h** on that thread.

**First lift.** One running, zero waiting. The test is underway. Back to skiing.

**Second lift.** One running, one waiting. The email thread is still running. Cairn Ski says *Waiting elsewhere*.

That's my favorite little detail. The other agent, the one I forgot about, needs a decision. When I stop, its thread gets the top spot on my watch. I can skim the latest agent message. If the thread has a mobile link, **Open phone** sends a Garmin Connect notification that takes me straight there.

**Third lift.** The email fix is ready for review. On the idle thread I choose **Reply**, press START on the empty keyboard and pick **Check the diff**.

> Check the diff for regressions. Run focused tests. Cite file and line. Leave the code unchanged.

I read the destination and the prompt. The confirmation opens on **Cancel**. I know my thumbs.

I choose **Send**.

And we lose signal.

## Congratulations, your ski pass includes a distributed systems interview

Would you press Send again?

This is the welcome email bug.

The Mac might have started the review and lost the response on the way back. So before it calls the T3 Code CLI, Cairn records a fingerprint of the request. When the CLI confirms delivery, the Mac saves the outcome. The watch can ask what happened to that ticket without submitting the work again.

If the Mac crashed in the middle, sometimes the honest answer is *I don't know*. Cairn blocks the same prompt to the same destination for three minutes, even across a restart. I can check the conversation on my phone.

The zero on the Ski screen gets the same treatment. One project fails to load and nobody else is waiting? You get a question mark. Lose the connection for fifteen minutes and the numbers disappear.

I learned to care about this at 6:56 a.m. on the first trip. The Mac had passed its own connection test. The watch said *Riprova*. The private network had dropped 36 connections from my iPhone to the port I'd put the bridge on. The Mac had proved it could talk to itself.

## Run it yourself

Cairn is an independent project. My setup is a fēnix 8 AMOLED 43 mm, an iPhone with Garmin Connect and Tailscale, and an awake Apple silicon Mac running T3 Code. The [developer build](../README.md#build-and-install) goes on over USB. For the Connect IQ editions, [start with the demo and pair your Mac](setup.md). Cairn is free and [MIT licensed](../LICENSE).

The Ski field gets counts and the state of one thread. My prompts stay off that screen. Garmin handles the skiing.

And yes, the keyboard survived. Q made it onto the watch by the skin of its teeth.

I've put a surprising amount of work into making a computer I can look at for one second and then happily ignore for another run.
