<script>
    import { isKaProgram } from "./program-data.js";

    let { programData = null } = $props();

    const PAGE_SIZE = 10;

    let posts = $state([]);
    let draft = $state("");
    let sending = $state(false);
    let composerOpen = $state(false);
    let loading = $state(false);
    let hasMore = $state(false);
    let page = 0;
    let loadedFor = null;

    function avatarSrc(avatar, ka) {
        if (ka) return "https://cdn.kastatic.org" + (avatar || "");
        if (!avatar) return "/CDN/images/avatars/bobert-cool.png";
        return `/CDN/images/avatars/${avatar}.png`;
    }

    function mapDiscussion(discussion, ka) {
        return {
            id: discussion.id || `${discussion.created}-${discussion.content}`,
            avatar: avatarSrc(discussion.author?.avatar, ka),
            nickname: discussion.author?.nickname || "Unknown",
            time: new Date(discussion.created).toDateString(),
            content: discussion.content,
            likeCount: discussion.likeCount ?? 0
        };
    }

    async function loadPage(pageIndex) {
        if (!programData?.id) return;
        const ka = isKaProgram(programData);
        loading = true;
        try {
            let url;
            if (ka) {
                url = `/API/getDiscussions?id=${programData.id.slice(3)}&isKAProgram=true`;
                hasMore = false;
            } else {
                const ids = programData.discussions || [];
                const slice = ids.slice(pageIndex * PAGE_SIZE, pageIndex * PAGE_SIZE + PAGE_SIZE);
                hasMore = (pageIndex + 1) * PAGE_SIZE < ids.length;
                if (slice.length === 0) return;
                url = `/API/getDiscussions?ids=${slice.join(",")}`;
            }

            const response = await fetch(url);
            const discussions = await response.json();
            if (!Array.isArray(discussions)) return;

            const mapped = discussions.map(discussion => mapDiscussion(discussion, ka));
            posts = pageIndex === 0 ? mapped : [...posts, ...mapped];
            page = pageIndex;
        } catch (err) {
            console.error(err);
        } finally {
            loading = false;
        }
    }

    $effect(() => {
        const id = programData?.id;
        if (!id || loadedFor === id) return;
        loadedFor = id;
        posts = [];
        page = 0;
        loadPage(0);
    });

    async function createDiscussion(type) {
        if (isKaProgram(programData)) {
            alert("Cannot comment on KA program from vxsacademy");
            return;
        }
        if (!programData?.id) {
            alert("Cannot comment on a new program");
            return;
        }
        if (draft.trim().length === 0 || sending) return;

        sending = true;
        try {
            const response = await fetch("/API/create_discussion", {
                method: "POST",
                headers: { "Content-Type": "application/json" },
                body: JSON.stringify({
                    type,
                    program: programData.id,
                    content: draft
                })
            });
            const text = await response.text();
            if (text.toLowerCase().includes("error")) {
                alert(text);
                return;
            }

            draft = "";
            const commentsResponse = await fetch(`/API/getDiscussions?ids=${text}`);
            const comments = await commentsResponse.json();
            if (Array.isArray(comments) && comments[0]) {
                posts = [...posts, mapDiscussion(comments[0], false)];
            }
            composerOpen = false;
        } catch (err) {
            console.error(err);
            alert("Could not send that message.");
        } finally {
            sending = false;
        }
    }
</script>

<div id="discussion-list">
    <div class="post">
        <div>
            <span class="avatar-wrapper">
                <img src="/CDN/images/avatars/bobert-cool.png" alt="User avatar" class="avatar">
            </span>
        </div>
        <div
            class="dicussion-body"
            onfocusin={() => composerOpen = true}
            onfocusout={() => { if (!sending) composerOpen = false; }}
        >
            <textarea class="content discussion-input" placeholder="type a message" bind:value={draft}></textarea>
            <div class="discussion-stats" style:height={composerOpen || sending ? "auto" : "0px"}>
                <button class="button" type="button" disabled={sending} onclick={() => createDiscussion("C")}>
                    {sending ? "Sending..." : "Send As Comment"}
                </button>
                <button class="button" type="button" disabled={sending} style:display={sending ? "none" : "inline-block"} onclick={() => createDiscussion("Q")}>
                    Send As Question
                </button>
            </div>
        </div>
    </div>

    {#each posts as post (post.id)}
        <div class="post">
            <div>
                <span class="avatar-wrapper">
                    <img src={post.avatar} alt="User avatar" class="avatar">
                </span>
            </div>
            <div class="dicussion-body">
                <div class="author-wrapper">
                    <span class="nickname">{post.nickname}</span>
                    <span class="post-timestamp">{post.time}</span>
                </div>
                <div class="content">{post.content}</div>
                <div class="discussion-stats">
                    <button class="button" type="button">Comment</button>
                    <span><img src="/CDN/images/icons/like.svg" style="transform: translate(0px, 1px) scale(1.25);" alt=""></span>
                    <span>{post.likeCount}</span>
                    <span><img src="/CDN/images/icons/like.svg" style="transform: translate(0px, 3px) scale(1.25, -1.25);" alt=""></span>
                    <span><img src="/CDN/images/icons/report.svg" style="transform: translate(3px, 2px) scale(1.25);" alt=""> Report</span>
                </div>
            </div>
        </div>
    {/each}

    {#if hasMore}
        <button class="button" type="button" style="display: block; margin: auto;" disabled={loading} onclick={() => loadPage(page + 1)}>
            {loading ? "Loading..." : "Load More"}
        </button>
    {/if}
</div>
