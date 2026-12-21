<script>
    import { onMount } from "svelte";
    import ProjectIcon from "../ProjectIcon.svelte";
    import DiscussionList from "./DiscussionList.svelte";
    import ProgramEditor from "./ProgramEditor.svelte";
    import { getProgramId, isKaProgram, loadProgramData, timeSince } from "./program-data.js";

    const programId = getProgramId();
    const currentUser = typeof userData !== "undefined" ? userData : null;
    const tabs = ["About", "Forks", "Documentation", "Help"];
    const FORKS_PAGE_SIZE = 16;

    // Plain object. A deep $state proxy cannot be postMessage'd into the sandbox.
    let programData = $state.raw(null);
    let title = $state(programId === "new" ? "New Program" : "Loading…");
    let loadError = $state("");
    let selectedTab = $state(0);

    let hasLiked = $state(false);
    let likeCount = $state(0);
    let likePending = $state(false);
    // Stays true for a cooldown period after each request finishes.
    let likeBusy = $state(false);

    let parentTitle = $state("");
    let parentDeleted = $state(false);

    let docsHtml = $state("");

    const forksCache = new Map();
    let forks = $state([]);
    let forksSort = $state("top");
    let forksPage = $state(0);
    let forksLoading = $state(false);
    let forksStarted = false;
    let forksAbort = new AbortController();

    const isOwner = $derived(!!(programData?.author && currentUser && programData.author.id === currentUser.id));
    const canEditTitle = $derived(!!programData && (!programData.author || isOwner));
    const showSocial = $derived(!!programData?.author);
    const parentId = $derived(typeof programData?.parent === "string" && programData.parent.length > 0 ? programData.parent : null);
    const hasMoreForks = $derived(!!programData?.forks && forksPage * FORKS_PAGE_SIZE < programData.forks.length);
    const likeLabel = $derived(
        likePending ? (hasLiked ? "Unliking..." : "Liking...")
        : currentUser && hasLiked ? "Liked!"
        : "Like"
    );

    function formatWhen(ts) {
        return new Date(ts).toLocaleString("en-US", { timeZone: "UTC" });
    }

    function editTitle() {
        const next = window.prompt("Enter a new title:", title || "New Program");
        if (next === null) return;
        title = next.length === 0 ? "New Program" : next;
        if (programData) programData.title = title;
    }

    async function toggleLike() {
        if (!programData) return;
        if (isKaProgram(programData)) {
            alert("KA programs cannot be liked from vxsacademy");
            return;
        }
        if (!currentUser) {
            alert("You must be logged in to like a program");
            return;
        }

        likePending = true;
        likeBusy = true;
        try {
            const response = await fetch("/API/like_program", {
                method: "POST",
                body: programId
            });
            const text = await response.text();
            if (text.toLowerCase().includes("error")) {
                alert(text);
            } else if (text === "200") {
                likeCount += hasLiked ? -1 : 1;
                hasLiked = !hasLiked;
            }
        } finally {
            likePending = false;
            setTimeout(() => {
                likeBusy = false;
            }, 5000);
        }
    }

    async function deleteProgram() {
        if (confirm("Are you sure you want to delete this project? This cannot be undone!") !== true) return;
        const response = await fetch("/API/delete_program", {
            method: "POST",
            body: programId
        });
        const text = await response.text();
        if (text.toLowerCase().includes("error")) {
            alert(text);
        } else {
            window.location.href = "/computer-programming/";
        }
    }

    async function loadForks(page) {
        if (!programData?.forks) return;
        const { signal } = forksAbort;
        forksLoading = true;
        const sortKey = forksSort === "top" ? "likeCount" : "created";
        const refs = [...programData.forks].sort((a, b) => (b[sortKey] || 0) - (a[sortKey] || 0));
        const batch = [];
        for (const { id } of refs.slice(page * FORKS_PAGE_SIZE, (page + 1) * FORKS_PAGE_SIZE)) {
            if (!forksCache.has(id)) {
                try {
                    const response = await fetch(`/CDN/programs/${id}.json`, { signal });
                    forksCache.set(id, response.ok ? await response.json() : null);
                } catch {
                    if (signal.aborted) return;
                    forksCache.set(id, null);
                }
                if (signal.aborted) return;
            }
            const program = forksCache.get(id);
            if (program) batch.push(program);
        }
        forks = page === 0 ? batch : [...forks, ...batch];
        forksPage = page + 1;
        forksLoading = false;
    }

    function reloadForks() {
        forks = [];
        forksPage = 0;
        forksAbort.abort();
        forksAbort = new AbortController();
        loadForks(0);
    }

    function changeForksSort(sort) {
        if (sort === forksSort) return;
        forksSort = sort;
        reloadForks();
    }

    async function loadParentTitle(id) {
        try {
            const response = await fetch(`/CDN/programs/${id}.json`);
            if (!response.ok) throw new Error("missing");
            parentTitle = (await response.json()).title;
        } catch {
            parentDeleted = true;
        }
    }

    async function loadDocs() {
        const response = await fetch("/CDN/computer-programming/docs-pjs.html");
        docsHtml = await response.text();
    }

    $effect(() => {
        if (selectedTab === 1 && programData?.forks?.length && !forksStarted) {
            forksStarted = true;
            reloadForks();
        }
    });

    onMount(async () => {
        try {
            const data = await loadProgramData();
            title = data.title || "New Program";
            hasLiked = !!data.hasLiked;
            likeCount = data.likeCount || 0;
            programData = data;
        } catch (err) {
            console.error(err);
            loadError = "Could not load this program.";
            title = "Program not found";
            return;
        }
        if (parentId) loadParentTitle(parentId);
        if (programData.type === "pjs") loadDocs().catch(err => console.error(err));
    });
</script>

<link rel="stylesheet" href="/CDN/computer-programming/program.css" type="text/css">
<link rel="stylesheet" href="/CDN/computer-programming/editor.css" type="text/css">

<h2 id="program-title">
    <span>{title}</span>
    {#if canEditTitle}
        <button id="edit-title-btn" type="button" onclick={editTitle}>Edit Title</button>
    {/if}
</h2>

{#if loadError}
    <p style="text-align: center;">{loadError}</p>
{/if}

<ProgramEditor {programData} bind:title />

<br><br>

<div style="text-align: center; margin-bottom: 40px;">
    {#if showSocial}
        {#if isOwner}
            <button class="button" type="button" onclick={deleteProgram}>
                Delete
                <img src="/CDN/images/icons/delete.svg" style="transform: translate(2px, 2px) scale(1.2);" alt="delete">
            </button>
        {/if}
        <button class="button" type="button" onclick={toggleLike} disabled={likeBusy}>
            <span>{likeLabel}</span>
            <img src="/CDN/images/icons/like.svg" style="transform: translate(3px, 2px) scale(1.25);" alt="like">
            <span> · {likeCount}</span>
        </button>
        <button class="button" type="button">
            Report
            <img src="/CDN/images/icons/report.svg" style="transform: translate(3px, 2px) scale(1.25);" alt="report">
        </button>
    {/if}
</div>

<div id="tab-bar">
    {#each tabs as name, index}
        <button
            class="tab-tab"
            class:tab-tab-selected={selectedTab === index}
            type="button"
            onclick={() => selectedTab = index}
        >{name}</button>
    {/each}
</div>
<div id="tab-content">
    <div class="tab-page" id="about-tab" style:display={selectedTab === 0 ? "block" : "none"}>
        {#if programData?.id && programData.author}
            {#if parentId}
                <h3 id="forked-from">
                    Forked From:
                    {#if parentTitle}
                        <a href={"/computer-programming/" + parentId} style="text-decoration: none; color: rgb(0, 140, 60);">{parentTitle}</a>
                    {:else if parentDeleted}
                        Deleted Program
                    {/if}
                </h3>
            {/if}
            <h3 id="program-author">
                Created By:
                <a
                    href={(isKaProgram(programData) ? "https://www.khanacademy.org/profile/" : "/profile/id_") + programData.author.id}
                    target="_blank"
                    style="text-decoration: none; color: rgb(0, 140, 60);"
                >{programData.author.nickname}</a>
                (Updated {timeSince(programData.lastSaved)} ago)
            </h3>
            <span>Hidden: No</span>
            <span>Created: {formatWhen(programData.created)}</span>
            <span>Updated: {formatWhen(programData.lastSaved)}</span>
            <br><br>
        {/if}

        <DiscussionList {programData} {currentUser} />
    </div>

    <div class="tab-page" style:display={selectedTab === 1 ? "block" : "none"}>
        <h1 style="margin-top: 32px;">Forks</h1>
        <div style="margin-top: -40px; text-align: right;">
            <button class="list-tab-btn" class:selected={forksSort === "top"} type="button" onclick={() => changeForksSort("top")}>Top</button>
            <button class="list-tab-btn" class:selected={forksSort === "recent"} type="button" onclick={() => changeForksSort("recent")}>Recent</button>
        </div>

        <div style="height: 2px; background-color: rgb(200, 200, 200); margin-bottom: 20px; margin-top: 20px;"></div>

        {#if programData && !(programData.forks?.length)}
            <h3 style="text-align: center;">This program currently has no forks.</h3>
        {:else}
            <div class="programs-grid">
                {#each forks as fork (fork.id)}
                    {#if fork.author}
                        <ProjectIcon
                            id={fork.id}
                            title={fork.title}
                            type={fork.type}
                            likeCount={fork.likeCount || 0}
                            forkCount={fork.forkCount ?? fork.forks?.length ?? 0}
                            author={fork.author}
                            isKA={isKaProgram(fork)}
                        />
                    {/if}
                {/each}
            </div>
        {/if}

        <br><br>
        {#if programData?.forks?.length}
            <button class="button" type="button" style="display: block; margin: auto;" disabled={!hasMoreForks || forksLoading} onclick={() => loadForks(forksPage)}>
                {forksLoading ? "Loading..." : "Load More Projects"}
            </button>
        {/if}
        <br><br>
    </div>

    <div class="tab-page" style:display={selectedTab === 2 ? "block" : "none"}>
        {#if programData?.type === "pjs"}
            {#if docsHtml}
                {@html docsHtml}
            {:else}
                <p>Loading documentation...</p>
            {/if}
        {:else if programData}
            <p>Documentation for this program type is not available yet.</p>
        {/if}
    </div>

    <div class="tab-page" style:display={selectedTab === 3 ? "block" : "none"}>
        <h2>What can I not do?</h2>
        <div>
            <a href="/tos">Terms of Service & Community Rules</a>
        </div>
        <br><br>

        <h2>What is this?</h2>
        <div>
            This is VExcess Academy's IDE (integrated development environment) for programming.
            <br>
            Go here to learn programming: <a href="/computer-programming">Computer Programming</a>
        </div>
        <br><br>

        <h2>Other Editor Stuff</h2>
        <div>
            Click the plus button to create a new file.
            <br>
            Click the "X" button to delete a file.
            <br>
            Double click on an editor tab to rename the file.
        </div>
        <br><br>

        <h2>Editor Shortcuts</h2>
        <div>There are plenty of shortcuts that the editor supports, but here are the most commonly used ones.</div>
        <table>
            <thead>
                <tr>
                    <th>Shortcut</th>
                    <th>Action</th>
                </tr>
            </thead>
            <tbody>
                <tr><td>CTRL + Z</td><td>undo</td></tr>
                <tr><td>CTRL + Y</td><td>redo</td></tr>
                <tr><td>CTRL + C</td><td>copy</td></tr>
                <tr><td>CTRL + X</td><td>cut</td></tr>
                <tr><td>CTRL + V</td><td>paste</td></tr>
                <tr><td>CTRL + A</td><td>select all</td></tr>
                <tr><td>CTRL + F</td><td>search</td></tr>
                <tr><td>CTRL + H</td><td>search & replace</td></tr>
                <tr><td>CTRL + S</td><td>save</td></tr>
                <tr><td>CTRL + ENTER</td><td>run code</td></tr>
                <tr><td>CTRL + /</td><td>toggle line comment</td></tr>
                <tr><td>TAB</td><td>increase indent</td></tr>
                <tr><td>SHIFT + TAB</td><td>decrease indent</td></tr>
                <tr><td>SHIFT + LEFT</td><td>select left</td></tr>
                <tr><td>SHIFT + RIGHT</td><td>select right</td></tr>
                <tr><td>SHIFT + UP</td><td>select up</td></tr>
                <tr><td>SHIFT + DOWN</td><td>select down</td></tr>
                <tr><td>CTRL + ALT + UP</td><td>add multi-cursor above on Windows</td></tr>
                <tr><td>CTRL + ALT + DOWN</td><td>add multi-cursor below on Windows</td></tr>
                <tr><td>CTRL + SHIFT + UP</td><td>add multi-cursor above on Linux</td></tr>
                <tr><td>CTRL + SHIFT + DOWN</td><td>add multi-cursor below on Linux</td></tr>
                <tr><td>CTRL + K + 0</td><td>collapse all code blocks</td></tr>
                <tr><td>CTRL + K + J</td><td>uncollapse all code blocks</td></tr>
                <tr><td>ESC</td><td>collapse multi-cursors</td></tr>
                <tr><td>ALT + UP</td><td>move line up</td></tr>
                <tr><td>ALT + DOWN</td><td>move line down</td></tr>
            </tbody>
        </table>
    </div>
</div>
