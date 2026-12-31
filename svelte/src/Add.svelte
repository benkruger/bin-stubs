<script>
  let { a, b } = $props();
  const sum = $derived(a + b);
</script>

<p>{sum}</p>
