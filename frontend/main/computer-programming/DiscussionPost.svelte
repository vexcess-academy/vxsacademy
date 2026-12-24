<script>
    import { slide } from "svelte/transition";
    import DiscussionPost from "./DiscussionPost.svelte";
    import DiscussionMessageContent from "./DiscussionMessageContent.svelte";

    let {
        post,
        isReply = false,
        canInteract = false,
        currentUser = null,
        votePendingId = null,
        threadOpen = false,
        threadLoading = false,
        replyDraft = "",
        replySending = false,
        onVote,
        onToggleThread,
        onReplyDraft,
        onSubmitReply,
        onEdit,
        onDelete
    } = $props();

    let composerOpen = $state(false);
    let menuOpen = $state(false);
    let menuEl = $state(null);
    let editing = $state(false);
    let editDraft = $state("");
    let editSaving = $state(false);

    $effect(() => {
        if (!menuOpen) return;

        function closeIfOutside(event) {
            if (menuEl && !menuEl.contains(event.target)) menuOpen = false;
        }

        document.addEventListener("pointerdown", closeIfOutside);
        return () => document.removeEventListener("pointerdown", closeIfOutside);
    });

    // Count comes from thread ids so it is available before replies are loaded.
    const replyCount = $derived(post.thread?.length ?? 0);
    const replyLabel = $derived(
        threadLoading ? "Loading..."
        : replyCount === 0 ? "Reply"
        : replyCount === 1 ? "1 reply"
        : `${replyCount} replies`
    );
    const composerAvatar = $derived(
        currentUser?.avatar
            ? `/CDN/images/avatars/${currentUser.avatar}.png`
            : "/CDN/images/avatars/bobert-cool.png"
    );
    const isAuthor = $derived(!!currentUser && post.authorId === currentUser.id);

    function startEdit() {
        menuOpen = false;
        editing = true;
        editDraft = post.content ?? "";
    }

    async function saveEdit() {
        if (editSaving || editDraft.trim().length === 0) return;
        editSaving = true;
        try {
            const ok = await onEdit?.(post, editDraft);
            if (ok) editing = false;
        } finally {
            editSaving = false;
        }
    }

    function requestDelete() {
        menuOpen = false;
        onDelete?.(post);
    }

    function messagePermalink() {
        const programId = window.location.pathname.split("/")[2];
        const url = new URL(window.location.origin);
        url.pathname = `/computer-programming/${programId}`;
        url.search = `?discussion=${post.id}`;
        return url.toString();
    }

    async function copyMessageLink() {
        menuOpen = false;
        const link = messagePermalink();
        try {
            await navigator.clipboard.writeText(link);
        } catch {
            window.prompt("Copy link:", link);
        }
    }
</script>

<div class="post" class:thread-reply={isReply} id={"discussion-" + post.id}>
    <div>
        <span class="avatar-wrapper">
            <img src={post.avatar} alt="User avatar" class="avatar">
        </span>
    </div>
    <div class="dicussion-body">
        <div class="author-wrapper">
            <span class="nickname">{post.nickname}</span>
            <span class="post-timestamp">{post.time}</span>
            {#if post.type === "Q"}
                <span class="discussion-type-badge">Question</span>
            {/if}
        </div>
        {#if editing}
            <textarea class="content discussion-input" bind:value={editDraft}></textarea>
            <div class="discussion-stats">
                <button class="button" type="button" disabled={editSaving} onclick={saveEdit}>
                    {editSaving ? "Saving..." : "Save"}
                </button>
                <button class="button" type="button" disabled={editSaving} onclick={() => editing = false}>
                    Cancel
                </button>
            </div>
        {:else}
            <DiscussionMessageContent content={post.content} embedPrograms={true} />
            <div class="discussion-stats">
                {#if !isReply}
                    <button
                        class="thread-toggle"
                        type="button"
                        disabled={threadLoading}
                        aria-expanded={threadOpen}
                        onclick={() => onToggleThread?.(post.id)}
                    >
                        {replyLabel}
                    </button>
                {/if}
                <button
                    class="vote-btn like"
                    type="button"
                    class:voted={post.userVote === "like"}
                    disabled={!canInteract || votePendingId === post.id}
                    onclick={() => onVote?.(post, "like")}
                    aria-label="Like"
                >
                    <span class="vote-icon"></span>
                </button>
                <span class="vote-count">{post.likeCount}</span>
                <button
                    class="vote-btn dislike"
                    type="button"
                    class:voted={post.userVote === "dislike"}
                    disabled={!canInteract || votePendingId === post.id}
                    onclick={() => onVote?.(post, "dislike")}
                    aria-label="Dislike"
                >
                    <span class="vote-icon"></span>
                </button>
                <div class="discussion-stats-end">
                    <span class="report-btn"><span class="report-icon"></span> Report</span>
                    <div class="post-menu" bind:this={menuEl}>
                        <button
                            class="post-menu-btn"
                            type="button"
                            aria-label="Message options"
                            aria-expanded={menuOpen}
                            onclick={() => menuOpen = !menuOpen}
                        >More ▾</button>
                        {#if menuOpen}
                            <div class="post-menu-dropdown">
                                <button type="button" onclick={copyMessageLink}>Copy link</button>
                                {#if canInteract && isAuthor}
                                    <button type="button" onclick={startEdit}>Edit</button>
                                    <button type="button" onclick={requestDelete}>Delete</button>
                                {/if}
                            </div>
                        {/if}
                    </div>
                </div>
            </div>
        {/if}
    </div>
</div>

{#if !isReply && threadOpen}
    <div class="discussion-replies" transition:slide={{ duration: 220 }}>
        {#each post.replies ?? [] as reply (reply.id)}
            <DiscussionPost
                post={reply}
                isReply={true}
                {canInteract}
                {currentUser}
                {votePendingId}
                {onVote}
                {onEdit}
                {onDelete}
            />
        {/each}
        {#if canInteract}
            <div
                class="post thread-reply-composer"
                onfocusin={() => composerOpen = true}
                onfocusout={() => { if (!replySending) composerOpen = false; }}
            >
                <div>
                    <span class="avatar-wrapper">
                        <img src={composerAvatar} alt="User avatar" class="avatar">
                    </span>
                </div>
                <div class="dicussion-body">
                    <textarea
                        class="content discussion-input"
                        placeholder="type a message"
                        value={replyDraft}
                        oninput={(e) => onReplyDraft?.(e.currentTarget.value)}
                    ></textarea>
                    <div class="discussion-stats discussion-stats-collapse" style:height={composerOpen || replySending ? "auto" : "0px"}>
                        <button class="button" type="button" disabled={replySending} onclick={() => onSubmitReply?.()}>
                            {replySending ? "Sending..." : "Send"}
                        </button>
                    </div>
                </div>
            </div>
        {/if}
    </div>
{/if}
