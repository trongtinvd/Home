// Species.js
// A simplified tree of life from LUCA down to modern animals.
//
// NOTE: Listing every species on Earth (millions) isn't practical, so the tree
// is clade-level for most of life and species-level for well-known animals.
// Extend it by adding more T(...) nodes anywhere in SPECIES_TREE.
//
// T(name, [aliases], ...children)
//   name     : scientific / canonical name
//   aliases  : other names (common names, old names), matched case-insensitively
//   children : descendant nodes

function T(name, aliases, ...children) {
  // Aliases are optional: T("Name", child1, child2) also works.
  if (!Array.isArray(aliases)) {
    if (aliases) children.unshift(aliases);
    aliases = [];
  }
  return { name, aliases, children };
}

const SPECIES_TREE =
T("LUCA", ["last universal common ancestor", "last universal common ancestor (luca)"],

  // ───────────────────────── BACTERIA ─────────────────────────
  T("Bacteria", ["eubacteria"],
    T("Proteobacteria", ["proteobacteria"],
      T("Escherichia coli", ["e. coli", "e coli"]),
      T("Salmonella enterica", ["salmonella"]),
      T("Vibrio cholerae", ["cholera bacterium"]),
      T("Helicobacter pylori", ["h. pylori"]),
      T("Pseudomonas aeruginosa")
    ),
    T("Firmicutes", ["bacillota"],
      T("Bacillus subtilis"),
      T("Staphylococcus aureus", ["staph aureus", "mrsa"]),
      T("Lactobacillus acidophilus", ["lactobacillus"]),
      T("Clostridium botulinum")
    ),
    T("Actinobacteria", ["actinomycetota"],
      T("Mycobacterium tuberculosis", ["tb bacterium"]),
      T("Streptomyces coelicolor")
    ),
    T("Cyanobacteria", ["blue-green algae"],
      T("Synechococcus elongatus"),
      T("Prochlorococcus marinus")
    ),
    T("Spirochaetes", ["spirochetes"],
      T("Treponema pallidum"),
      T("Borrelia burgdorferi")
    ),
    T("Chlamydiae",
      T("Chlamydia trachomatis")
    )
  ),

  // ───────────────────────── ARCHAEA ─────────────────────────
  T("Archaea", ["archaebacteria"],
    T("Euryarchaeota",
      T("Methanococcus jannaschii"),
      T("Halobacterium salinarum"),
      T("Methanobrevibacter smithii")
    ),
    T("Thermoproteota", ["crenarchaeota"],
      T("Sulfolobus acidocaldarius"),
      T("Nitrosopumilus maritimus")
    ),
    T("Asgard archaea", ["asgardarchaeota"],
      T("Lokiarchaeum")
    )
  ),

  // ───────────────────────── EUKARYA ─────────────────────────
  // (Three-domain layout. Modern phylogenies nest Eukaryota inside Asgard
  //  archaea; to use that two-domain view, move the Eukaryota node there.)
  T("Eukaryota", ["eukarya", "eukaryotes"],

    T("Archaeplastida",
      T("Rhodophyta", ["red algae"]),
      T("Chlorophyta", ["green algae"],
        T("Chlamydomonas reinhardtii"),
        T("Ulva lactuca", ["sea lettuce"])
      ),
      T("Plantae", ["plants", "plant", "viridiplantae"],
        T("Bryophyta", ["mosses", "moss"]),
        T("Pteridophyta", ["ferns", "fern"]),
        T("Gymnosperms", ["gymnospermae", "conifers"],
          T("Pinus sylvestris", ["scots pine"]),
          T("Ginkgo biloba", ["ginkgo"])
        ),
        T("Angiosperms", ["flowering plants", "angiospermae"],
          T("Arabidopsis thaliana", ["thale cress"]),
          T("Oryza sativa", ["rice"]),
          T("Zea mays", ["maize", "corn"]),
          T("Triticum aestivum", ["wheat"]),
          T("Solanum lycopersicum", ["tomato"]),
          T("Solanum tuberosum", ["potato"]),
          T("Quercus robur", ["english oak", "oak"]),
          T("Rosa", ["rose"]),
          T("Helianthus annuus", ["sunflower"])
        )
      )
    ),

    T("SAR", ["sar supergroup"],
      T("Stramenopiles", ["heterokonts"],
        T("Diatoms", ["bacillariophyta", "diatom"]),
        T("Brown algae", ["phaeophyceae"],
          T("Macrocystis pyrifera", ["giant kelp", "kelp"])
        ),
        T("Phytophthora infestans", ["potato blight"])
      ),
      T("Alveolata",
        T("Plasmodium falciparum", ["malaria parasite"]),
        T("Paramecium", ["paramecium caudatum"]),
        T("Dinoflagellates", ["dinoflagellata"])
      ),
      T("Rhizaria",
        T("Foraminifera"),
        T("Radiolaria")
      )
    ),

    T("Excavata",
      T("Euglena", ["euglena gracilis"]),
      T("Trypanosoma brucei", ["sleeping sickness parasite"]),
      T("Giardia lamblia", ["giardia"])
    ),

    T("Amorphea",
      T("Amoebozoa",
        T("Amoeba proteus", ["amoeba"]),
        T("Dictyostelium discoideum", ["slime mold", "slime mould"])
      ),

      T("Opisthokonta",

        T("Fungi", ["fungus", "fungi kingdom"],
          T("Saccharomyces cerevisiae", ["baker's yeast", "yeast", "brewer's yeast"]),
          T("Penicillium chrysogenum", ["penicillium"]),
          T("Aspergillus niger"),
          T("Agaricus bisporus", ["button mushroom", "mushroom"]),
          T("Amanita muscaria", ["fly agaric"]),
          T("Candida albicans")
        ),

        T("Choanoflagellatea", ["choanoflagellates"],
          T("Monosiga brevicollis")
        ),

        // ───────────────────── ANIMALIA ─────────────────────
        T("Animalia", ["animals", "animal", "metazoa"],

          T("Porifera", ["sponges", "sponge"],
            T("Demospongiae"),
            T("Euplectella aspergillum", ["venus flower basket"])
          ),
          T("Ctenophora", ["comb jellies"],
            T("Mnemiopsis leidyi", ["sea walnut"])
          ),
          T("Placozoa",
            T("Trichoplax adhaerens")
          ),
          T("Cnidaria",
            T("Anthozoa", ["corals", "sea anemones"],
              T("Acropora millepora", ["staghorn coral", "coral"]),
              T("Actinia equina", ["beadlet anemone", "sea anemone"])
            ),
            T("Scyphozoa", ["true jellyfish"],
              T("Aurelia aurita", ["moon jelly", "jellyfish"])
            ),
            T("Hydrozoa",
              T("Hydra vulgaris", ["hydra"]),
              T("Physalia physalis", ["portuguese man o' war"])
            )
          ),

          T("Bilateria",

            // ─────────── Protostomes ───────────
            T("Protostomia",

              T("Ecdysozoa",
                T("Nematoda", ["roundworms", "roundworm"],
                  T("Caenorhabditis elegans", ["c. elegans"]),
                  T("Ascaris lumbricoides")
                ),
                T("Tardigrada", ["water bears", "water bear"],
                  T("Hypsibius dujardini")
                ),
                T("Arthropoda", ["arthropods", "arthropod"],
                  T("Chelicerata",
                    T("Arachnida", ["arachnids"],
                      T("Araneae", ["spiders", "spider"],
                        T("Latrodectus mactans", ["black widow"]),
                        T("Araneus diadematus", ["garden spider"])
                      ),
                      T("Scorpiones", ["scorpions", "scorpion"],
                        T("Androctonus australis", ["fat-tailed scorpion"])
                      ),
                      T("Acari", ["mites and ticks", "ticks", "mites"],
                        T("Ixodes scapularis", ["deer tick"])
                      )
                    ),
                    T("Xiphosura", ["horseshoe crabs"],
                      T("Limulus polyphemus", ["atlantic horseshoe crab", "horseshoe crab"])
                    )
                  ),
                  T("Myriapoda",
                    T("Chilopoda", ["centipedes", "centipede"],
                      T("Scolopendra gigantea", ["amazonian giant centipede"])
                    ),
                    T("Diplopoda", ["millipedes", "millipede"])
                  ),
                  T("Pancrustacea",
                    T("Crustacea", ["crustaceans", "crustacean"],
                      T("Decapoda", ["decapods"],
                        T("Homarus americanus", ["american lobster", "lobster"]),
                        T("Cancer pagurus", ["edible crab", "crab"]),
                        T("Penaeus monodon", ["tiger prawn", "shrimp"])
                      ),
                      T("Daphnia pulex", ["water flea"]),
                      T("Euphausia superba", ["antarctic krill", "krill"])
                    ),
                    T("Hexapoda",
                      T("Insecta", ["insects", "insect"],
                        T("Coleoptera", ["beetles", "beetle"],
                          T("Coccinella septempunctata", ["seven-spot ladybird", "ladybug", "ladybird"]),
                          T("Lucanus cervus", ["stag beetle"])
                        ),
                        T("Lepidoptera", ["butterflies and moths"],
                          T("Danaus plexippus", ["monarch butterfly", "butterfly"]),
                          T("Bombyx mori", ["silkworm", "silk moth"])
                        ),
                        T("Hymenoptera", ["bees, wasps and ants"],
                          T("Apis mellifera", ["honey bee", "honeybee", "western honey bee"]),
                          T("Formica rufa", ["red wood ant", "ant"]),
                          T("Vespula vulgaris", ["common wasp", "wasp"])
                        ),
                        T("Diptera", ["true flies"],
                          T("Drosophila melanogaster", ["fruit fly"]),
                          T("Musca domestica", ["housefly", "house fly"]),
                          T("Anopheles gambiae", ["malaria mosquito", "mosquito"])
                        ),
                        T("Orthoptera", ["grasshoppers and crickets"],
                          T("Locusta migratoria", ["migratory locust", "locust"]),
                          T("Acheta domesticus", ["house cricket", "cricket"])
                        ),
                        T("Blattodea", ["cockroaches and termites"],
                          T("Periplaneta americana", ["american cockroach", "cockroach"])
                        ),
                        T("Odonata", ["dragonflies and damselflies"],
                          T("Anax imperator", ["emperor dragonfly", "dragonfly"])
                        )
                      )
                    )
                  )
                )
              ),

              T("Spiralia",
                T("Mollusca", ["molluscs", "mollusks", "mollusk", "mollusc"],
                  T("Gastropoda", ["snails and slugs"],
                    T("Helix pomatia", ["roman snail", "snail"]),
                    T("Limax maximus", ["leopard slug", "slug"])
                  ),
                  T("Bivalvia", ["bivalves"],
                    T("Crassostrea gigas", ["pacific oyster", "oyster"]),
                    T("Mytilus edulis", ["blue mussel", "mussel"])
                  ),
                  T("Cephalopoda", ["cephalopods"],
                    T("Octopus vulgaris", ["common octopus", "octopus"]),
                    T("Sepia officinalis", ["common cuttlefish", "cuttlefish"]),
                    T("Architeuthis dux", ["giant squid", "squid"]),
                    T("Nautilus pompilius", ["nautilus"])
                  )
                ),
                T("Annelida", ["segmented worms"],
                  T("Lumbricus terrestris", ["common earthworm", "earthworm"]),
                  T("Hirudo medicinalis", ["medicinal leech", "leech"])
                ),
                T("Platyhelminthes", ["flatworms"],
                  T("Schmidtea mediterranea", ["planarian"]),
                  T("Taenia solium", ["pork tapeworm", "tapeworm"])
                ),
                T("Rotifera", ["rotifers"])
              )
            ),

            // ─────────── Deuterostomes ───────────
            T("Deuterostomia",

              T("Echinodermata", ["echinoderms"],
                T("Asteroidea", ["sea stars", "starfish"],
                  T("Pisaster ochraceus", ["ochre sea star"])
                ),
                T("Echinoidea", ["sea urchins"],
                  T("Strongylocentrotus purpuratus", ["purple sea urchin", "sea urchin"])
                ),
                T("Holothuroidea", ["sea cucumbers", "sea cucumber"])
              ),
              T("Hemichordata", ["acorn worms"]),

              T("Chordata", ["chordates"],
                T("Cephalochordata", ["lancelets"],
                  T("Branchiostoma lanceolatum", ["amphioxus", "lancelet"])
                ),
                T("Tunicata", ["urochordata", "tunicates", "sea squirts"],
                  T("Ciona intestinalis", ["sea squirt"])
                ),

                T("Vertebrata", ["vertebrates", "vertebrate"],

                  T("Agnatha", ["jawless fish"],
                    T("Petromyzon marinus", ["sea lamprey", "lamprey"]),
                    T("Eptatretus stoutii", ["pacific hagfish", "hagfish"])
                  ),

                  T("Gnathostomata", ["jawed vertebrates"],

                    T("Chondrichthyes", ["cartilaginous fish"],
                      T("Carcharodon carcharias", ["great white shark", "white shark"]),
                      T("Rhincodon typus", ["whale shark"]),
                      T("Sphyrna lewini", ["scalloped hammerhead", "hammerhead shark"]),
                      T("Manta birostris", ["giant oceanic manta ray", "manta ray"]),
                      T("Shark", ["sharks", "selachimorpha"])
                    ),

                    T("Osteichthyes", ["bony fish"],

                      T("Actinopterygii", ["ray-finned fish"],
                        T("Danio rerio", ["zebrafish"]),
                        T("Salmo salar", ["atlantic salmon", "salmon"]),
                        T("Oncorhynchus mykiss", ["rainbow trout", "trout"]),
                        T("Thunnus thynnus", ["atlantic bluefin tuna", "tuna"]),
                        T("Carassius auratus", ["goldfish"]),
                        T("Anguilla anguilla", ["european eel", "eel"]),
                        T("Hippocampus", ["seahorse", "seahorses"]),
                        T("Amphiprion ocellaris", ["clownfish", "ocellaris clownfish"]),
                        T("Gadus morhua", ["atlantic cod", "cod"])
                      ),

                      T("Sarcopterygii", ["lobe-finned fish"],
                        T("Latimeria chalumnae", ["coelacanth"]),
                        T("Dipnoi", ["lungfish"],
                          T("Neoceratodus forsteri", ["australian lungfish"])
                        ),

                        T("Tetrapoda", ["tetrapods"],

                          T("Amphibia", ["amphibians", "amphibian"],
                            T("Anura", ["frogs and toads"],
                              T("Rana temporaria", ["common frog", "frog"]),
                              T("Bufo bufo", ["common toad", "toad"]),
                              T("Xenopus laevis", ["african clawed frog"]),
                              T("Dendrobates tinctorius", ["dyeing poison dart frog", "poison dart frog"])
                            ),
                            T("Caudata", ["salamanders and newts", "urodela"],
                              T("Ambystoma mexicanum", ["axolotl"]),
                              T("Salamandra salamandra", ["fire salamander", "salamander"]),
                              T("Lissotriton vulgaris", ["smooth newt", "newt"])
                            ),
                            T("Gymnophiona", ["caecilians"])
                          ),

                          T("Amniota", ["amniotes"],

                            // ──────── Synapsids ────────
                            T("Synapsida",
                              T("Mammalia", ["mammals", "mammal"],

                                T("Monotremata", ["monotremes"],
                                  T("Ornithorhynchus anatinus", ["platypus", "duck-billed platypus"]),
                                  T("Tachyglossus aculeatus", ["short-beaked echidna", "echidna"])
                                ),

                                T("Marsupialia", ["marsupials", "marsupial"],
                                  T("Macropus rufus", ["red kangaroo", "kangaroo"]),
                                  T("Phascolarctos cinereus", ["koala"]),
                                  T("Vombatus ursinus", ["common wombat", "wombat"]),
                                  T("Sarcophilus harrisii", ["tasmanian devil"]),
                                  T("Didelphis virginiana", ["virginia opossum", "opossum"])
                                ),

                                T("Placentalia", ["placentals", "eutheria", "placental mammals"],

                                  T("Afrotheria",
                                    T("Proboscidea", ["elephants"],
                                      T("Loxodonta africana", ["african bush elephant", "african elephant"]),
                                      T("Elephas maximus", ["asian elephant", "elephant"])
                                    ),
                                    T("Sirenia", ["sea cows"],
                                      T("Trichechus manatus", ["west indian manatee", "manatee"])
                                    ),
                                    T("Orycteropus afer", ["aardvark"])
                                  ),

                                  T("Xenarthra",
                                    T("Choloepus didactylus", ["two-toed sloth", "sloth"]),
                                    T("Dasypus novemcinctus", ["nine-banded armadillo", "armadillo"]),
                                    T("Myrmecophaga tridactyla", ["giant anteater", "anteater"])
                                  ),

                                  T("Boreoeutheria",

                                    T("Euarchontoglires",
                                      T("Rodentia", ["rodents", "rodent"],
                                        T("Mus musculus", ["house mouse", "mouse"]),
                                        T("Rattus norvegicus", ["brown rat", "rat"]),
                                        T("Castor canadensis", ["north american beaver", "beaver"]),
                                        T("Cavia porcellus", ["guinea pig"]),
                                        T("Sciurus vulgaris", ["red squirrel", "squirrel"])
                                      ),
                                      T("Lagomorpha",
                                        T("Oryctolagus cuniculus", ["european rabbit", "rabbit"]),
                                        T("Lepus europaeus", ["european hare", "hare"])
                                      ),
                                      T("Primates", ["primate"],
                                        T("Strepsirrhini", ["lemurs and lorises"],
                                          T("Lemur catta", ["ring-tailed lemur", "lemur"])
                                        ),
                                        T("Haplorhini",
                                          T("Tarsiidae", ["tarsiers"]),
                                          T("Platyrrhini", ["new world monkeys"],
                                            T("Cebus capucinus", ["white-headed capuchin", "capuchin"]),
                                            T("Callithrix jacchus", ["common marmoset", "marmoset"])
                                          ),
                                          T("Catarrhini",
                                            T("Cercopithecidae", ["old world monkeys"],
                                              T("Macaca mulatta", ["rhesus macaque", "macaque"]),
                                              T("Papio anubis", ["olive baboon", "baboon"])
                                            ),
                                            T("Hylobatidae", ["gibbons"],
                                              T("Hylobates lar", ["lar gibbon", "gibbon"])
                                            ),
                                            T("Hominidae", ["great apes", "hominids", "great ape"],
                                              T("Pongo pygmaeus", ["bornean orangutan", "orangutan"]),
                                              T("Gorilla gorilla", ["western gorilla", "gorilla"]),
                                              T("Pan troglodytes", ["common chimpanzee", "chimpanzee", "chimp"]),
                                              T("Pan paniscus", ["bonobo"]),
                                              T("Homo", ["humans genus"],
                                                T("Homo neanderthalensis", ["neanderthal", "neandertal"]),
                                                T("Homo erectus"),
                                                T("Homo sapiens", ["human", "humans", "modern human"])
                                              )
                                            )
                                          )
                                        )
                                      )
                                    ),

                                    T("Laurasiatheria",
                                      T("Eulipotyphla", ["hedgehogs, moles and shrews"],
                                        T("Erinaceus europaeus", ["european hedgehog", "hedgehog"]),
                                        T("Talpa europaea", ["european mole", "mole"])
                                      ),
                                      T("Chiroptera", ["bats", "bat"],
                                        T("Pipistrellus pipistrellus", ["common pipistrelle", "pipistrelle"]),
                                        T("Desmodus rotundus", ["common vampire bat", "vampire bat"]),
                                        T("Pteropus vampyrus", ["large flying fox", "flying fox", "fruit bat"])
                                      ),
                                      T("Perissodactyla", ["odd-toed ungulates"],
                                        T("Equus caballus", ["horse", "domestic horse"]),
                                        T("Equus africanus asinus", ["donkey", "ass"]),
                                        T("Equus quagga", ["plains zebra", "zebra"]),
                                        T("Rhinocerotidae", ["rhinoceroses", "rhinos"],
                                          T("Ceratotherium simum", ["white rhinoceros", "white rhino", "rhinoceros", "rhino"])
                                        ),
                                        T("Tapirus terrestris", ["south american tapir", "tapir"])
                                      ),
                                      T("Artiodactyla", ["even-toed ungulates"],
                                        T("Suina", ["pigs and peccaries"],
                                          T("Sus scrofa", ["wild boar"]),
                                          T("Sus scrofa domesticus", ["domestic pig", "pig"])
                                        ),
                                        T("Tylopoda",
                                          T("Camelus dromedarius", ["dromedary", "arabian camel", "camel"]),
                                          T("Lama glama", ["llama"])
                                        ),
                                        T("Ruminantia", ["ruminants"],
                                          T("Bos taurus", ["cattle", "cow", "domestic cattle"]),
                                          T("Ovis aries", ["sheep", "domestic sheep"]),
                                          T("Capra hircus", ["goat", "domestic goat"]),
                                          T("Cervus elaphus", ["red deer", "deer"]),
                                          T("Giraffa camelopardalis", ["giraffe"]),
                                          T("Bison bison", ["american bison", "bison"])
                                        ),
                                        T("Hippopotamus amphibius", ["hippopotamus", "hippo", "common hippopotamus"]),
                                        T("Cetacea", ["whales", "cetaceans", "whale"],
                                          T("Mysticeti", ["baleen whales"],
                                            T("Balaenoptera musculus", ["blue whale"]),
                                            T("Megaptera novaeangliae", ["humpback whale"])
                                          ),
                                          T("Odontoceti", ["toothed whales"],
                                            T("Physeter macrocephalus", ["sperm whale"]),
                                            T("Orcinus orca", ["orca", "killer whale"]),
                                            T("Tursiops truncatus", ["common bottlenose dolphin", "bottlenose dolphin", "dolphin"])
                                          )
                                        )
                                      ),
                                      T("Pholidota", ["pangolins"],
                                        T("Manis pentadactyla", ["chinese pangolin", "pangolin"])
                                      ),
                                      T("Carnivora", ["carnivorans", "carnivoran"],
                                        T("Feliformia",
                                          T("Felidae", ["cats", "felids", "cat family"],
                                            T("Felis catus", ["domestic cat", "cat", "house cat"]),
                                            T("Felis silvestris", ["wildcat", "european wildcat"]),
                                            T("Lynx lynx", ["eurasian lynx", "lynx"]),
                                            T("Panthera", ["big cats"],
                                              T("Panthera leo", ["lion"]),
                                              T("Panthera tigris", ["tiger"]),
                                              T("Panthera pardus", ["leopard"]),
                                              T("Panthera onca", ["jaguar"])
                                            ),
                                            T("Acinonyx jubatus", ["cheetah"])
                                          ),
                                          T("Hyaenidae", ["hyenas"],
                                            T("Crocuta crocuta", ["spotted hyena", "hyena"])
                                          ),
                                          T("Herpestidae", ["mongooses"],
                                            T("Suricata suricatta", ["meerkat"])
                                          )
                                        ),
                                        T("Caniformia",
                                          T("Canidae", ["dogs", "canids", "dog family"],
                                            T("Canis", ["canis genus"],
                                              T("Canis lupus", ["gray wolf", "grey wolf", "wolf"],
                                                T("Canis lupus familiaris", ["dog", "domestic dog", "canis familiaris"])
                                              ),
                                              T("Canis latrans", ["coyote"]),
                                              T("Canis aureus", ["golden jackal", "jackal"])
                                            ),
                                            T("Vulpes vulpes", ["red fox", "fox"])
                                          ),
                                          T("Ursidae", ["bears", "bear"],
                                            T("Ursus arctos", ["brown bear", "grizzly bear", "grizzly"]),
                                            T("Ursus maritimus", ["polar bear"]),
                                            T("Ailuropoda melanoleuca", ["giant panda", "panda"])
                                          ),
                                          T("Mustelidae", ["weasels", "mustelids"],
                                            T("Lutra lutra", ["european otter", "otter"]),
                                            T("Meles meles", ["european badger", "badger"]),
                                            T("Mustela putorius furo", ["ferret", "domestic ferret"])
                                          ),
                                          T("Pinnipedia", ["seals", "pinnipeds"],
                                            T("Phoca vitulina", ["harbor seal", "harbour seal", "seal"]),
                                            T("Odobenus rosmarus", ["walrus"]),
                                            T("Zalophus californianus", ["california sea lion", "sea lion"])
                                          )
                                        )
                                      )
                                    )
                                  )
                                )
                              )
                            ),

                            // ──────── Sauropsids ────────
                            T("Sauropsida", ["reptiles and birds"],

                              T("Lepidosauria",
                                T("Rhynchocephalia",
                                  T("Sphenodon punctatus", ["tuatara"])
                                ),
                                T("Squamata", ["lizards and snakes"],
                                  T("Lacertilia", ["lizards", "lizard"],
                                    T("Iguana iguana", ["green iguana", "iguana"]),
                                    T("Pogona vitticeps", ["central bearded dragon", "bearded dragon"]),
                                    T("Chamaeleo calyptratus", ["veiled chameleon", "chameleon"]),
                                    T("Varanus komodoensis", ["komodo dragon"]),
                                    T("Gekko gecko", ["tokay gecko", "gecko"])
                                  ),
                                  T("Serpentes", ["snakes", "snake"],
                                    T("Python bivittatus", ["burmese python", "python"]),
                                    T("Boa constrictor", ["boa"]),
                                    T("Naja naja", ["indian cobra", "cobra"]),
                                    T("Crotalus atrox", ["western diamondback rattlesnake", "rattlesnake"]),
                                    T("Vipera berus", ["european adder", "adder"])
                                  )
                                )
                              ),

                              T("Testudines", ["turtles", "turtle", "tortoises"],
                                T("Chelonia mydas", ["green sea turtle", "sea turtle"]),
                                T("Chelydra serpentina", ["common snapping turtle", "snapping turtle"]),
                                T("Testudo hermanni", ["hermann's tortoise", "tortoise"]),
                                T("Aldabrachelys gigantea", ["aldabra giant tortoise", "giant tortoise"])
                              ),

                              T("Archosauria", ["archosaurs"],
                                T("Crocodylia", ["crocodilians"],
                                  T("Crocodylus niloticus", ["nile crocodile", "crocodile"]),
                                  T("Alligator mississippiensis", ["american alligator", "alligator"]),
                                  T("Gavialis gangeticus", ["gharial"])
                                ),
                                T("Dinosauria", ["dinosaurs", "dinosaur"],
                                  T("Aves", ["birds", "bird"],
                                    T("Palaeognathae", ["ratites and tinamous"],
                                      T("Struthio camelus", ["common ostrich", "ostrich"]),
                                      T("Dromaius novaehollandiae", ["emu"]),
                                      T("Apteryx mantelli", ["north island brown kiwi", "kiwi"])
                                    ),
                                    T("Neognathae",
                                      T("Galloanserae", ["fowl"],
                                        T("Gallus gallus domesticus", ["chicken", "domestic chicken"]),
                                        T("Gallus gallus", ["red junglefowl", "junglefowl"]),
                                        T("Meleagris gallopavo", ["wild turkey", "turkey"]),
                                        T("Anas platyrhynchos", ["mallard", "duck"]),
                                        T("Anser anser", ["greylag goose", "goose"]),
                                        T("Cygnus olor", ["mute swan", "swan"])
                                      ),
                                      T("Neoaves",
                                        T("Columba livia", ["rock dove", "pigeon", "feral pigeon"]),
                                        T("Spheniscidae", ["penguins"],
                                          T("Aptenodytes forsteri", ["emperor penguin", "penguin"])
                                        ),
                                        T("Strigiformes", ["owls", "owl"],
                                          T("Bubo scandiacus", ["snowy owl"]),
                                          T("Tyto alba", ["barn owl"])
                                        ),
                                        T("Accipitriformes", ["hawks and eagles"],
                                          T("Haliaeetus leucocephalus", ["bald eagle", "eagle"]),
                                          T("Buteo buteo", ["common buzzard", "buzzard"])
                                        ),
                                        T("Falco peregrinus", ["peregrine falcon", "falcon"]),
                                        T("Trochilidae", ["hummingbirds"],
                                          T("Archilochus colubris", ["ruby-throated hummingbird", "hummingbird"])
                                        ),
                                        T("Psittaciformes", ["parrots", "parrot"],
                                          T("Ara macao", ["scarlet macaw", "macaw"]),
                                          T("Melopsittacus undulatus", ["budgerigar", "budgie"])
                                        ),
                                        T("Passeriformes", ["songbirds", "perching birds", "passerines"],
                                          T("Corvus corax", ["common raven", "raven"]),
                                          T("Corvus corone", ["carrion crow", "crow"]),
                                          T("Passer domesticus", ["house sparrow", "sparrow"]),
                                          T("Taeniopygia guttata", ["zebra finch"]),
                                          T("Erithacus rubecula", ["european robin", "robin"]),
                                          T("Parus major", ["great tit"])
                                        )
                                      )
                                    )
                                  )
                                )
                              )
                            )
                          )
                        )
                      )
                    )
                  )
                )
              )
            )
          )
        )
      )
    )
  )
);

// ───────────────────────── Indexing ─────────────────────────

function normalizeSpeciesName(s) {
  return String(s).trim().toLowerCase().replace(/\s+/g, " ");
}

// key (normalized name or alias) -> node ; node -> parent node
const _nodeByKey = new Map();
const _parentOf = new Map();

(function buildIndex(node, parent) {
  _parentOf.set(node, parent);
  for (const key of [node.name, ...node.aliases]) {
    const k = normalizeSpeciesName(key);
    // First definition wins if an alias collides with another node.
    if (!_nodeByKey.has(k)) _nodeByKey.set(k, node);
  }
  for (const child of node.children) buildIndex(child, node);
})(SPECIES_TREE, null);

// ───────────────────────── Query ─────────────────────────

/**
 * Returns true if speciesA "is" speciesB according to the tree:
 * i.e. A is the same taxon as B, or A descends from B.
 *   speciesIs("Canis lupus familiaris", "Mammalia") -> true
 *   speciesIs("dog", "wolf")                        -> true
 *   speciesIs("Homo sapiens", "Aves")               -> false
 *   speciesIs("Unicorn", "Mammalia")                -> false  (A not in tree)
 *
 * @param {string} speciesA
 * @param {string} speciesB
 * @returns {boolean}
 */
function speciesIs(speciesA, speciesB) {
  if (typeof speciesA !== "string" || typeof speciesB !== "string") return false;

  const a = _nodeByKey.get(normalizeSpeciesName(speciesA));
  if (!a) return false;                 // A isn't in the tree
  const b = _nodeByKey.get(normalizeSpeciesName(speciesB));
  if (!b) return false;                 // B isn't in the tree

  for (let cur = a; cur; cur = _parentOf.get(cur)) {
    if (cur === b) return true;
  }
  return false;
}

// Exports (works in browsers, Node/CommonJS, and ES-module bundlers via global fallback)
if (typeof module !== "undefined" && module.exports) {
  module.exports = { speciesIs, SPECIES_TREE };
}
if (typeof window !== "undefined") {
  window.speciesIs = speciesIs;
  window.SPECIES_TREE = SPECIES_TREE;
}
