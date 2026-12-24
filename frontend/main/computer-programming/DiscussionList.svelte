<script>
    import { tick } from "svelte";
    import { isKaProgram } from "./program-data.js";
    import DiscussionPost from "./DiscussionPost.svelte";

    let { programData = null, currentUser = null } = $props();

    const PAGE_SIZE = 10;

    let posts = $state([]);
    let draft = $state("");
    let sending = $state(false);
    let composerOpen = $state(false);
    let loading = $state(false);
    let hasMore = $state(false);
    let page = 0;
    let loadedFor = null;
    let discussionSort = $state("recent");
    /** Top-level post ids in display order; only recomputed on load or sort filter click. */
    let displayIds = $state([]);
    let loadingAll = $state(false);
    let openThreadIds = $state([]);
    let loadingThreadId = $state(null);
    let replyDrafts = $state({});
    let replySendingId = $state(null);
    let votePendingId = $state(null);

    const ka = $derived(!!programData && isKaProgram(programData));
    const canInteract = $derived(!ka);

    function computeDisplayIds() {
        const list = [...posts];
        if (discussionSort === "top") {
            list.sort((a, b) => {
                const score = (b.likeCount ?? 0) - (a.likeCount ?? 0);
                if (score !== 0) return score;
                return (b.created ?? 0) - (a.created ?? 0);
            });
        } else {
            list.sort((a, b) => (b.created ?? 0) - (a.created ?? 0));
        }
        displayIds = list.map(p => p.id);
    }

    function topLevelPost(id) {
        return posts.find(p => p.id === id);
    }

    function avatarSrc(avatar, isKa) {
        if (isKa) return "https://cdn.kastatic.org" + (avatar || "");
        if (!avatar) return "/CDN/images/avatars/bobert-cool.png";
        return `/CDN/images/avatars/${avatar}.png`;
    }

    function mapDiscussion(discussion, isKa, { topLevel = true } = {}) {
        const created = discussion.created ?? Date.now();
        const mapped = {
            id: discussion.id || `${created}-${discussion.content}`,
            avatar: avatarSrc(discussion.author?.avatar, isKa),
            nickname: discussion.author?.nickname || "Unknown",
            authorId: discussion.author?.id ?? null,
            time: new Date(created).toDateString(),
            created,
            content: discussion.content,
            type: discussion.type === "Q" ? "Q" : "C",
            likeCount: discussion.likeCount ?? 0,
            userVote: discussion.userVote ?? null
        };
        // Only top-level messages have a thread. `thread` is the server's list of
        // reply ids (used for the count before anything is fetched). `replies` is
        // the loaded reply objects, filled in when the thread is opened.
        if (topLevel) {
            mapped.thread = Array.isArray(discussion.thread) ? [...discussion.thread] : [];
            mapped.replies = [];
            mapped.repliesLoaded = false;
        }
        return mapped;
    }

    async function fetchDiscussionsByIds(ids, { topLevel = true } = {}) {
        if (!ids.length) return [];
        const response = await fetch(`/API/getDiscussions?ids=${ids.join(",")}`);
        const discussions = await response.json();
        if (!Array.isArray(discussions)) return [];
        return discussions.map(d => mapDiscussion(d, ka, { topLevel }));
    }

    async function loadThreadReplies(postId) {
        const post = posts.find(p => p.id === postId);
        if (!post || post.repliesLoaded) return;
        // Fetch reply documents for the ids stored on the top-level message.
        const ids = post.thread || [];
        if (!ids.length) {
            posts = posts.map(p => p.id === postId ? { ...p, replies: [], repliesLoaded: true } : p);
            return;
        }

        const fetched = await fetchDiscussionsByIds(ids, { topLevel: false });
        const byId = new Map(fetched.map(r => [r.id, r]));
        const replies = ids
            .map(id => byId.get(id))
            .filter(Boolean)
            .sort((a, b) => (a.created ?? 0) - (b.created ?? 0));
        posts = posts.map(p => p.id === postId ? { ...p, replies, repliesLoaded: true } : p);
    }

    async function toggleThread(postId) {
        if (openThreadIds.includes(postId)) {
            openThreadIds = openThreadIds.filter(id => id !== postId);
            return;
        }

        loadingThreadId = postId;
        try {
            await loadThreadReplies(postId);
            if (!openThreadIds.includes(postId)) {
                openThreadIds = [...openThreadIds, postId];
            }
        } catch (err) {
            console.error(err);
            alert("Could not load that thread.");
        } finally {
            loadingThreadId = null;
        }
    }

    async function loadPage(pageIndex) {
        if (!programData?.id) return;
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

            const mapped = discussions.map(d => mapDiscussion(d, ka));
            posts = pageIndex === 0 ? mapped : [...posts, ...mapped];
            if (pageIndex === 0) {
                computeDisplayIds();
            } else {
                const known = new Set(displayIds);
                const appended = mapped.map(p => p.id).filter(id => !known.has(id));
                if (appended.length) displayIds = [...displayIds, ...appended];
            }
            page = pageIndex;
        } catch (err) {
            console.error(err);
        } finally {
            loading = false;
        }
    }

    async function loadAllPages() {
        if (ka || !hasMore || loadingAll) return;
        loadingAll = true;
        try {
            let next = page;
            while (hasMore) {
                await loadPage(next + 1);
                next += 1;
            }
        } finally {
            loadingAll = false;
        }
    }

    async function changeDiscussionSort(sort) {
        const switched = discussionSort !== sort;
        discussionSort = sort;
        if (switched && sort === "top") await loadAllPages();
        computeDisplayIds();
    }

    function discussionQueryId() {
        return new URLSearchParams(window.location.search).get("discussion");
    }

    function findLoadedDiscussion(targetId) {
        if (posts.some(p => p.id === targetId)) {
            return { parentId: null };
        }
        const parent = posts.find(p => (p.thread || []).includes(targetId));
        if (parent) return { parentId: parent.id };
        return null;
    }

    async function locateDiscussion(targetId) {
        let found = findLoadedDiscussion(targetId);
        while (!found && hasMore && !ka) {
            const prevPage = page;
            await loadPage(page + 1);
            if (page === prevPage) break;
            found = findLoadedDiscussion(targetId);
        }
        return found;
    }

    let stopFocusTracking = null;

    function trackFocusedDiscussion(el) {
        stopFocusTracking?.();
        el.classList.add("discussion-focus");
        el.scrollIntoView({ behavior: "smooth", block: "start" });

        let idle;
        const ro = new ResizeObserver(() => {
            el.scrollIntoView({ behavior: "auto", block: "start" });
            clearTimeout(idle);
            idle = setTimeout(() => ro.disconnect(), 400);
        });
        ro.observe(el);
        const hardStop = setTimeout(() => {
            ro.disconnect();
            clearTimeout(idle);
        }, 2500);

        stopFocusTracking = () => {
            ro.disconnect();
            clearTimeout(idle);
            clearTimeout(hardStop);
            stopFocusTracking = null;
        };
    }

    async function focusDiscussionFromQuery() {
        const targetId = discussionQueryId();
        if (!targetId) return;

        try {
            const found = await locateDiscussion(targetId);
            if (!found) return;

            if (found.parentId) {
                await loadThreadReplies(found.parentId);
                if (!openThreadIds.includes(found.parentId)) {
                    openThreadIds = [...openThreadIds, found.parentId];
                }
            }

            await tick();
            const el = document.getElementById("discussion-" + targetId);
            if (el) trackFocusedDiscussion(el);
        } catch (err) {
            console.error(err);
        }
    }

    $effect(() => {
        const id = programData?.id;
        if (!id || loadedFor === id) return;
        stopFocusTracking?.();
        loadedFor = id;
        posts = [];
        displayIds = [];
        page = 0;
        discussionSort = "recent";
        openThreadIds = [];
        loadingThreadId = null;
        replyDrafts = {};
        loadPage(0).then(() => focusDiscussionFromQuery());
    });

    function updatePostInTree(list, postId, patch) {
        return list.map(post => {
            if (post.id === postId) return { ...post, ...patch };
            if (post.replies?.length) {
                return {
                    ...post,
                    replies: post.replies.map(r => r.id === postId ? { ...r, ...patch } : r)
                };
            }
            return post;
        });
    }

    async function voteDiscussion(post, vote) {
        if (!canInteract) {
            alert("Cannot vote on KA program discussions from vxsacademy");
            return;
        }
        if (!currentUser) {
            alert("You must be logged in to vote");
            return;
        }
        if (votePendingId === post.id) return;

        const prevLike = post.likeCount;
        const prevVote = post.userVote;
        let nextVote = vote;
        let delta = 0;
        if (prevVote === vote) {
            nextVote = null;
            delta = vote === "like" ? -1 : 1;
        } else if (prevVote === "like") {
            delta = vote === "dislike" ? -2 : -1;
        } else if (prevVote === "dislike") {
            delta = vote === "like" ? 2 : 1;
        } else {
            delta = vote === "like" ? 1 : -1;
        }

        votePendingId = post.id;
        posts = updatePostInTree(posts, post.id, {
            likeCount: prevLike + delta,
            userVote: nextVote
        });

        try {
            const response = await fetch("/API/vote_discussion", {
                method: "POST",
                headers: { "Content-Type": "application/json" },
                body: JSON.stringify({ id: post.id, vote })
            });
            const text = await response.text();
            if (text.toLowerCase().includes("error")) {
                alert(text);
                posts = updatePostInTree(posts, post.id, {
                    likeCount: prevLike,
                    userVote: prevVote
                });
                return;
            }
            const data = JSON.parse(text);
            const serverVote = Object.hasOwn(data, "userVote") ? data.userVote : nextVote;
            posts = updatePostInTree(posts, post.id, {
                likeCount: data.likeCount ?? prevLike + delta,
                userVote: serverVote
            });
        } catch (err) {
            console.error(err);
            posts = updatePostInTree(posts, post.id, {
                likeCount: prevLike,
                userVote: prevVote
            });
            alert("Could not register your vote.");
        } finally {
            votePendingId = null;
        }
    }

    async function createDiscussion(type) {
        if (!canInteract) {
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
            const comments = await fetchDiscussionsByIds([text.trim()]);
            if (comments[0]) {
                const newPost = comments[0];
                posts = [newPost, ...posts];
                displayIds = [newPost.id, ...displayIds.filter(id => id !== newPost.id)];
            }
            composerOpen = false;
        } catch (err) {
            console.error(err);
            alert("Could not send that message.");
        } finally {
            sending = false;
        }
    }

    async function submitReply(parentId) {
        if (!canInteract) {
            alert("Cannot comment on KA program from vxsacademy");
            return;
        }
        if (!currentUser) {
            alert("You must be logged in to reply");
            return;
        }
        if (!programData?.id || replySendingId || !parentId) return;
        const draftText = replyDrafts[parentId] ?? "";
        if (draftText.trim().length === 0) return;

        replySendingId = parentId;
        try {
            const response = await fetch("/API/create_discussion", {
                method: "POST",
                headers: { "Content-Type": "application/json" },
                body: JSON.stringify({
                    type: "C",
                    program: programData.id,
                    content: draftText,
                    parent: parentId
                })
            });
            const text = await response.text();
            if (text.toLowerCase().includes("error")) {
                alert(text);
                return;
            }

            const replies = await fetchDiscussionsByIds([text.trim()], { topLevel: false });
            const newReply = replies[0];
            if (newReply) {
                posts = posts.map(post => {
                    if (post.id !== parentId) return post;
                    return {
                        ...post,
                        replies: [...post.replies, newReply],
                        repliesLoaded: true,
                        // Keep the id list in sync so the reply count updates.
                        thread: post.thread.includes(newReply.id) ? post.thread : [...post.thread, newReply.id]
                    };
                });
            }
            replyDrafts = { ...replyDrafts, [parentId]: "" };
        } catch (err) {
            console.error(err);
            alert("Could not send that reply.");
        } finally {
            replySendingId = null;
        }
    }

    async function editDiscussion(post, content) {
        if (!canInteract) {
            alert("Cannot edit KA program discussions from vxsacademy");
            return false;
        }
        if (!currentUser) {
            alert("You must be logged in to edit a message");
            return false;
        }

        try {
            const response = await fetch("/API/edit_discussion", {
                method: "POST",
                headers: { "Content-Type": "application/json" },
                body: JSON.stringify({ id: post.id, content })
            });
            const text = await response.text();
            if (text.toLowerCase().includes("error")) {
                alert(text);
                return false;
            }
            posts = updatePostInTree(posts, post.id, { content });
            return true;
        } catch (err) {
            console.error(err);
            alert("Could not edit that message.");
            return false;
        }
    }

    async function deleteDiscussion(post) {
        if (!canInteract) {
            alert("Cannot delete KA program discussions from vxsacademy");
            return;
        }
        if (!currentUser) {
            alert("You must be logged in to delete a message");
            return;
        }
        if (confirm("Delete this message?") !== true) return;

        try {
            const response = await fetch("/API/delete_discussion", {
                method: "POST",
                body: post.id
            });
            const text = await response.text();
            if (text.toLowerCase().includes("error")) {
                alert(text);
                return;
            }

            const topLevel = posts.some(p => p.id === post.id);
            if (topLevel) {
                posts = posts.filter(p => p.id !== post.id);
                displayIds = displayIds.filter(id => id !== post.id);
                openThreadIds = openThreadIds.filter(id => id !== post.id);
            } else {
                posts = posts.map(parent => {
                    if (!parent.replies?.some(r => r.id === post.id) && !parent.thread?.includes(post.id)) {
                        return parent;
                    }
                    return {
                        ...parent,
                        replies: (parent.replies ?? []).filter(r => r.id !== post.id),
                        thread: (parent.thread ?? []).filter(id => id !== post.id)
                    };
                });
            }
        } catch (err) {
            console.error(err);
            alert("Could not delete that message.");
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
            <div class="discussion-stats discussion-stats-collapse" style:height={composerOpen || sending ? "auto" : "0px"}>
                <button class="button" type="button" disabled={sending || !canInteract} onclick={() => createDiscussion("C")}>
                    {sending ? "Sending..." : "Send As Comment"}
                </button>
                <button class="button" type="button" disabled={sending || !canInteract} style:display={sending ? "none" : "inline-block"} onclick={() => createDiscussion("Q")}>
                    Send As Question
                </button>
            </div>
        </div>
    </div>

    {#if !ka}
        <div class="discussion-sort-bar">
            <button class={["list-tab-btn", discussionSort === "top" && "selected"]} type="button" onclick={() => changeDiscussionSort("top")}>Top</button>
            <button class={["list-tab-btn", discussionSort === "recent" && "selected"]} type="button" onclick={() => changeDiscussionSort("recent")}>Recent</button>
            {#if loadingAll}
                <span class="discussion-sort-hint">Loading all comments…</span>
            {/if}
        </div>
    {/if}

    {#each displayIds as id (id)}
        {const post = $derived(topLevelPost(id))}
        {#if post}
            <div class="discussion-thread">
                <DiscussionPost
                    {post}
                    {canInteract}
                    {currentUser}
                    {votePendingId}
                    threadOpen={openThreadIds.includes(post.id)}
                    threadLoading={loadingThreadId === post.id}
                    replyDraft={replyDrafts[post.id] ?? ""}
                    replySending={replySendingId === post.id}
                    onVote={voteDiscussion}
                    onToggleThread={toggleThread}
                    onReplyDraft={(value) => replyDrafts = { ...replyDrafts, [post.id]: value }}
                    onSubmitReply={() => submitReply(post.id)}
                    onEdit={editDiscussion}
                    onDelete={deleteDiscussion}
                />
            </div>
        {/if}
    {/each}

    {#if hasMore}
        <button class="button" type="button" style="display: block; margin: auto;" disabled={loading || loadingAll} onclick={() => loadPage(page + 1)}>
            {loading ? "Loading..." : "Load More"}
        </button>
    {/if}
</div>
