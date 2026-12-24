<script>
    import ProjectIcon from "../ProjectIcon.svelte";
    import {
        splitMessageContent,
        extractProgramLinks,
        fetchProgramCards,
        isExternalLink,
    } from "./discussion-message.js";

    let { content = "", embedPrograms = false } = $props();

    const segments = $derived(splitMessageContent(content ?? ""));
    const programIds = $derived(embedPrograms ? extractProgramLinks(content ?? "") : []);

    let programCards = $state([]);

    $effect(() => {
        if (!embedPrograms || programIds.length === 0) {
            programCards = [];
            return;
        }

        let cancelled = false;
        const ids = programIds;

        fetchProgramCards(ids).then((map) => {
            if (cancelled) return;
            programCards = ids.map((id) => map.get(id)).filter(Boolean);
        });

        return () => {
            cancelled = true;
        };
    });
</script>

<div class="content discussion-message-content">
    <div class="discussion-message-text">
        {#each segments as segment, i (i)}
            {#if segment.kind === "text"}
                {segment.value}
            {:else}
                <a
                    class="discussion-link"
                    href={segment.href}
                    rel={isExternalLink(segment.href) ? "noopener noreferrer" : undefined}
                    target={isExternalLink(segment.href) ? "_blank" : undefined}
                >{segment.display}</a>
            {/if}
        {/each}
    </div>

    {#if embedPrograms && programCards.length > 0}
        <div class="discussion-program-embeds">
            {#each programCards as program (program.id)}
                <ProjectIcon
                    id={program.id}
                    title={program.title}
                    type={program.type}
                    likeCount={program.likeCount}
                    forkCount={program.forkCount}
                    author={program.author}
                    isKA={program.isKA}
                />
            {/each}
        </div>
    {/if}
</div>

<style>
    .discussion-message-content {
        text-align: left;
        margin-bottom: 14px;
    }

    .discussion-message-text {
        white-space: pre-wrap;
        word-break: break-word;
    }

    .discussion-link {
        color: rgb(0, 140, 60);
        word-break: break-word;
    }

    .discussion-link:hover {
        text-decoration: underline;
    }

    .discussion-program-embeds {
        display: flex;
        flex-direction: column;
        gap: 12px;
        margin-top: 12px;
        max-width: 200px;
    }

    .discussion-program-embeds :global(.program) {
        max-width: 200px;
        text-align: left;
    }
</style>
