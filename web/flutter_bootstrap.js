{{flutter_js}}
{{flutter_build_config}}

_flutter.loader.load({
  onEntrypointLoaded: async function(engineInitializer) {
    const appRunner = await engineInitializer.initializeEngine();
    
    // Remove the loading overlay
    const overlay = document.getElementById('loading-overlay');
    if (overlay) {
      overlay.remove();
    }
    
    // Reset body styles that were used for the loading screen
    document.body.style.backgroundColor = '';
    document.body.style.overflow = '';
    
    await appRunner.runApp();
  }
});
