//
//  AppComposition.swift
//  ChooseThere V2
//
//  Wires the live services. This is the only place that knows the concrete types.
//

@MainActor
enum AppComposition {
  static func makeAppModel() -> AppModel {
    let settings = SettingsStore()
    let location = LocationService()
    let maps = MapsOpener()
    return AppModel(
      open: { () throws(DataStoreError) -> AppServices in
        let store = try DataStore()
        let places = PlacesService(store: store, settings: settings)
        let visits = VisitService(store: store)
        let draw = DrawService(places: places, visits: visits, location: location)
        return AppServices(
          places: places, draw: draw, visits: visits, location: location, maps: maps,
          settings: settings)
      },
      erase: { () throws(DataStoreError) in
        try StoreRecovery.erase(settings: settings)
      })
  }
}
